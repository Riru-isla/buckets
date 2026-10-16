module Api
  module V1
    class MonthsController < ApplicationController
      # GET /api/v1/months
      def index
        months = current_household.months.newest_first
        render json: { months: months.map { |m| MonthSerializer.call(m, include_details: false) } }
      end

      # GET /api/v1/months/current
      def current
        render json: { month: MonthSerializer.call(current_household.current_month!) }
      end

      # GET /api/v1/months/:id
      def show
        render json: { month: MonthSerializer.call(find_month) }
      end

      # POST /api/v1/months/:id/close  -> returns the newly opened month
      #   { buckets: [{ bucket_id, action: carry_over|to_savings|none, target_bucket_id }],
      #     move_expected_expense_ids: [...] }
      def close
        next_month = ::Months::Close.call(
          find_month,
          leftovers: params.fetch(:buckets, []).map { |b| b.permit(:bucket_id, :action, :target_bucket_id).to_h.symbolize_keys },
          move_expected_expense_ids: Array(params[:move_expected_expense_ids])
        )
        render json: { month: MonthSerializer.call(next_month) }
      rescue ::Months::Close::NotOpen => e
        render_error(:unprocessable_content, "month_not_open", e.message)
      rescue ::Months::Close::InvalidInstructions => e
        render_error(:unprocessable_content, "invalid_close", e.message)
      end

      private

      def find_month
        current_household.months.find(params[:id])
      end
    end
  end
end
