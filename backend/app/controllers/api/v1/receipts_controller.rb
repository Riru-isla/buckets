module Api
  module V1
    # Receipt photos read by an AI model into proposed expenses for the user to
    # review. Accepting one is creating the expense with its receipt_id.
    class ReceiptsController < ApplicationController
      HISTORY_LIMIT = 50

      rate_limit to: 30, within: 1.minute, by: -> { current_user.id }, only: %i[create read],
                 with: -> { render_rate_limited }

      # GET /api/v1/receipts -> newest first
      def index
        receipts = current_household.receipts.newest_first.limit(HISTORY_LIMIT)
        render json: { receipts: receipts.map { ReceiptSerializer.call(it) } }
      end

      # GET /api/v1/receipts/:id
      def show
        render json: { receipt: ReceiptSerializer.call(find_receipt) }
      end

      # POST /api/v1/receipts (multipart) { photo } -> 202, read in the background
      def create
        receipt = current_household.receipts.new(created_by: current_user)
        receipt.photo.attach(params.require(:photo))
        receipt.save!
        ReadReceiptJob.perform_later(receipt)
        render json: { receipt: ReceiptSerializer.call(receipt) }, status: :accepted
      end

      # GET /api/v1/receipts/:id/photo -> the image (only with the household's login)
      def photo
        photo = find_receipt.photo
        send_data photo.download, type: photo.content_type, disposition: "inline", filename: photo.filename.to_s
      end

      # POST /api/v1/receipts/:id/read { provider (optional) } -> 202, read again
      # e.g. with another model when the first reading was wrong.
      def read
        receipt = find_receipt
        unless receipt.to_review? || receipt.failed?
          return render_error(:unprocessable_content, "not_readable", "Only receipts to review or that failed can be read again")
        end

        provider = params[:provider].presence&.to_s
        if provider && !Llm::Config.provider(provider)
          return render_error(:unprocessable_content, "invalid_provider", "That AI model isn't available. Pick another one.")
        end

        receipt.update!(status: :reading, error: nil)
        ReadReceiptJob.perform_later(receipt, provider)
        render json: { receipt: ReceiptSerializer.call(receipt) }, status: :accepted
      end

      # POST /api/v1/receipts/:id/reject -> discards the proposal; deleted for good
      # after Receipt::REJECTED_KEPT_FOR (deleted_on), undoable until then
      def reject
        receipt = find_receipt
        unless receipt.to_review? || receipt.failed?
          return render_error(:unprocessable_content, "not_rejectable", "Only receipts to review or that failed can be rejected")
        end

        receipt.reject!
        render json: { receipt: ReceiptSerializer.call(receipt) }
      end

      # POST /api/v1/receipts/:id/restore -> undoes a rejection (back to review)
      def restore
        receipt = find_receipt
        return render_error(:unprocessable_content, "not_rejected", "Only rejected receipts can be restored") unless receipt.rejected?

        receipt.restore!
        render json: { receipt: ReceiptSerializer.call(receipt) }
      end

      # DELETE /api/v1/receipts/:id -> deletes a rejected receipt and its photo now
      # (accepted ones go with their expense)
      def destroy
        receipt = find_receipt
        return render_error(:unprocessable_content, "not_rejected", "Only rejected receipts can be deleted") unless receipt.rejected?

        receipt.destroy!
        head :no_content
      end

      private

      def find_receipt
        current_household.receipts.find(params[:id])
      end
    end
  end
end
