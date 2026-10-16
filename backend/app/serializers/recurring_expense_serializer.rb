module RecurringExpenseSerializer
  def self.call(recurring)
    {
      id: recurring.id,
      bucket_id: recurring.bucket_id,
      bucket_name: recurring.bucket.name,
      bucket_color: recurring.bucket.color,
      category_id: recurring.category_id,
      category_name: recurring.category.name,
      description: recurring.description,
      amount: Money.format(recurring.amount),
      tags: recurring.tag_names,
      active: recurring.active?
    }
  end
end
