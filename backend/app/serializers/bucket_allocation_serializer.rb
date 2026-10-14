module BucketAllocationSerializer
  def self.call(allocation)
    {
      id: allocation.id,
      month_id: allocation.month_id,
      bucket_id: allocation.bucket_id,
      bucket_name: allocation.bucket.name,
      kind: allocation.bucket.kind,
      amount: Money.format(allocation.amount)
    }
  end
end
