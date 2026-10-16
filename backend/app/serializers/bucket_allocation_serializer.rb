module BucketAllocationSerializer
  # spent/expected: confirmed and still-expected expense totals for this bucket
  # in the allocation's month (pre-computed by the caller to avoid N+1 queries).
  def self.call(allocation, spent: nil, expected: nil)
    spent ||= allocation.month.expenses.confirmed.where(bucket_id: allocation.bucket_id).sum(:amount)
    expected ||= allocation.month.expenses.expected.where(bucket_id: allocation.bucket_id).sum(:amount)
    remaining = allocation.amount - spent
    {
      id: allocation.id,
      month_id: allocation.month_id,
      bucket_id: allocation.bucket_id,
      bucket_name: allocation.bucket.name,
      kind: allocation.bucket.kind,
      bucket_color: allocation.bucket.color,
      amount: Money.format(allocation.amount),
      spent: Money.format(spent),
      expected: Money.format(expected),
      remaining: Money.format(remaining),
      # What's free once the expected expenses are paid too (negative = over budget).
      free: Money.format(remaining - expected)
    }
  end
end
