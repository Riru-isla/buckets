module BucketSerializer
  def self.call(bucket)
    {
      id: bucket.id,
      name: bucket.name,
      kind: bucket.kind,
      monthly_amount: Money.format(bucket.monthly_amount),
      position: bucket.position,
      archived: bucket.archived?
    }
  end
end
