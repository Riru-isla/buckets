module ExpenseSerializer
  def self.call(expense)
    {
      id: expense.id,
      month_id: expense.month_id,
      bucket_id: expense.bucket_id,
      bucket_name: expense.bucket.name,
      bucket_color: expense.bucket.color,
      category_id: expense.category_id,
      category_name: expense.category.name,
      description: expense.description,
      amount: Money.format(expense.amount),
      status: expense.status,
      spent_on: expense.spent_on&.iso8601,
      note: expense.note,
      tags: expense.tag_names,
      recurring_expense_id: expense.recurring_expense_id,
      purchase_id: expense.purchase_id,
      purchase_name: expense.purchase&.name,
      repeats_monthly: expense.repeats_monthly?,
      created_by: expense.created_by&.display_name
    }
  end
end
