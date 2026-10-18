module Api
  module V1
    class PurchasesController < ApplicationController
      PLAN = %i[name category_id total_amount started_on note monthly_amount bucket_id].freeze

      rescue_from(SavingsMovement::InsufficientFunds) do |e|
        render_error(:unprocessable_content, "insufficient_funds", e.message)
      end

      # GET /api/v1/purchases -> still being paid first, then paid off
      def index
        purchases = current_household.purchases.includes(:category, :bucket)
                                     .order(Purchase.arel_table[:completed_at].asc.nulls_first, started_on: :desc, id: :desc)
        month = current_household.current_month!
        this_month = month.expenses.confirmed.where.not(purchase_id: nil).group(:purchase_id).sum(:amount)
        render json: {
          purchases: purchases.map { |p| PurchaseSerializer.call(p, paid_this_month: this_month.fetch(p.id, 0)) }
        }
      end

      # GET /api/v1/purchases/:id -> with every payment
      def show
        render_purchase(find_purchase)
      end

      # POST /api/v1/purchases
      #   { name, category_id, total_amount, started_on, note, monthly_amount, bucket_id,
      #     upfront: { amount, source: savings|before_tracking|other, savings_goal_id (from savings) },
      #     first_payment: this_month|next_month }
      def create
        upfront = params[:upfront]&.permit(:amount, :source)&.to_h&.symbolize_keys
        upfront&.merge!(savings_goal: current_household.savings_goal_for(params.dig(:upfront, :savings_goal_id)))
        purchase = ::Purchases::Create.call(
          household: current_household, user: current_user, attributes: params.permit(*PLAN),
          upfront: upfront, first_payment: params[:first_payment]
        )
        render_purchase(purchase, status: :created)
      end

      # PATCH /api/v1/purchases/:id { name, category_id, total_amount, note, monthly_amount, bucket_id }
      # Clearing monthly_amount stops the monthly payment.
      def update
        purchase = find_purchase
        purchase.update_plan!(params.permit(*PLAN))
        render_purchase(purchase)
      end

      # DELETE /api/v1/purchases/:id -> only while nothing has been paid or planned
      def destroy
        purchase = find_purchase
        if purchase.purchase_payments.exists? || purchase.expenses.exists?
          return render_error(:unprocessable_content, "has_payments",
                              "This purchase has payments, so it stays for your history")
        end

        purchase.transaction do
          purchase.recurring_expenses.destroy_all
          purchase.destroy!
        end
        head :no_content
      end

      # POST /api/v1/purchases/:id/payments { amount, source: savings|other, paid_on, description, savings_goal_id }
      # An extra payment outside the buckets, e.g. from savings.
      def pay
        purchase = find_purchase
        PurchasePayment.record!(purchase: purchase, amount: params.require(:amount),
                                source: params[:source].presence || "savings", paid_on: params[:paid_on].presence || Date.current,
                                description: params[:description], created_by: current_user,
                                savings_goal: current_household.savings_goal_for(params[:savings_goal_id]))
        render_purchase(purchase.reload, status: :created)
      end

      # GET /api/v1/purchases/:id/simulation?extra=300
      # What an extra payment now would change. Nothing is saved.
      def simulation
        purchase = find_purchase
        extra = BigDecimal(params[:extra].to_s)
        return render_error(:unprocessable_content, "invalid_amount", "Enter an amount greater than 0") unless extra.positive?

        now = purchase.payments_left
        after = purchase.payments_left(extra: extra)
        render json: {
          extra: Money.format(extra),
          remaining_after: Money.format([ purchase.remaining - extra, 0 ].max),
          payments_left: now,
          payments_left_after: after,
          months_saved: (now - after if now && after),
          last_payment_month: purchase.last_payment_month&.iso8601,
          last_payment_month_after: purchase.last_payment_month(extra: extra)&.iso8601
        }
      rescue ArgumentError
        render_error(:unprocessable_content, "invalid_amount", "Enter an amount greater than 0")
      end

      private

      def find_purchase
        current_household.purchases.find(params[:id])
      end

      def render_purchase(purchase, status: :ok)
        render json: { purchase: PurchaseSerializer.call(purchase, include_payments: true) }, status: status
      end
    end
  end
end
