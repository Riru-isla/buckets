module Purchases
  # Creates a purchase with its optional upfront payment and monthly payment.
  #
  #   attributes:    name, category_id, total_amount, started_on, note, monthly_amount, bucket_id
  #   upfront:       { amount:, source: "savings" | "before_tracking" | "other", savings_goal: (optional, from savings) }
  #   first_payment: "next_month" (default) or "this_month" (expected in the open month too)
  #
  # Outright from savings = upfront for the whole total, no monthly payment.
  # All or nothing: e.g. not enough savings for the upfront creates nothing.
  class Create
    def self.call(household:, user:, attributes:, upfront: nil, first_payment: "next_month")
      Purchase.transaction do
        purchase = household.purchases.create!(attributes.reverse_merge(started_on: Date.current))
        if upfront.present? && upfront[:amount].present?
          PurchasePayment.record!(
            purchase: purchase, amount: upfront[:amount], source: upfront[:source].presence || "savings",
            description: "Upfront payment", paid_on: purchase.started_on, created_by: user,
            savings_goal: upfront[:savings_goal]
          )
        end
        purchase.update_plan!
        # Only purchases still being paid have a monthly payment, so there is
        # always something to expect.
        monthly = purchase.monthly_payment
        monthly.expected_expense_for(household.current_month!).save! if monthly && first_payment.to_s == "this_month"
        purchase
      end
    end
  end
end
