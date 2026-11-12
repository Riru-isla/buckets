module BucketSerializer
  def self.call(bucket)
    {
      id: bucket.id,
      name: bucket.name,
      kind: bucket.kind,
      color: bucket.color,
      for_receipts: bucket.for_receipts,
      monthly_amount: Money.format(bucket.monthly_amount),
      position: bucket.position,
      archived: bucket.archived?
    }
  end
end
