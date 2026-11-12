module BucketAllocationSerializer
  # spent/expected: confirmed and still-expected expense totals for this bucket
  # in the allocation's month (pre-computed by the caller to avoid N+1 queries).
  def self.call(allocation, spent: nil, expected: nil)
    spent ||= allocation.spent
    expected ||= allocation.month.expenses.expected.where(bucket_id: allocation.bucket_id).sum(:amount)
    remaining = allocation.amount - spent
    {
      id: allocation.id,
      month_id: allocation.month_id,
      bucket_id: allocation.bucket_id,
      bucket_name: allocation.bucket.name,
      kind: allocation.bucket.kind,
      bucket_color: allocation.bucket.color,
      # New receipts go to this bucket.
      for_receipts: allocation.bucket.for_receipts,
      # Includes carried_over (from last month's leftover or overspending).
      amount: Money.format(allocation.amount),
      carried_over: Money.format(allocation.carried_over),
      spent: Money.format(spent),
      expected: Money.format(expected),
      remaining: Money.format(remaining),
      # What's free once the expected expenses are paid too (negative = over budget).
      free: Money.format(remaining - expected),
      # Decided when the month was closed (nil while it is open).
      leftover_amount: (Money.format(allocation.leftover_amount) if allocation.leftover_amount),
      leftover_action: allocation.leftover_action,
      leftover_target_bucket_id: allocation.leftover_target_bucket_id
    }
  end
end
