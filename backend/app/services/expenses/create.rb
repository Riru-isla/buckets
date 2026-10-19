module Expenses
  # Adds an expense to the household's open month. With `repeats_monthly`, it
  # also becomes a recurring expense so next months get an expected copy. With
  # `receipt`, that receipt is accepted: this is the expense it proposed.
  class Create
    def self.call(household:, user:, attributes:, repeats_monthly: false, receipt: nil)
      expense = household.expenses.new(attributes.merge(month: household.current_month!, created_by: user))
      expense.spent_on ||= Date.current if expense.confirmed?

      Expense.transaction do
        if repeats_monthly
          expense.recurring_expense = household.recurring_expenses.new(
            bucket: expense.bucket, category: expense.category, description: expense.description,
            amount: expense.amount, tag_names: expense.tag_names
          )
        end
        expense.save!
        receipt&.update!(status: :accepted, expense: expense)
      end
      expense
    end
  end
end
