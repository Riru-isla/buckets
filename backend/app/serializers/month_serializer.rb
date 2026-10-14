module MonthSerializer
  def self.call(month, include_allocations: true)
    data = {
      id: month.id,
      year: month.starts_on.year,
      month: month.starts_on.month,
      starts_on: month.starts_on.iso8601,
      ends_on: month.ends_on.iso8601,
      status: month.status,
      needs_closing: month.needs_closing?,
      total_allocated: Money.format(month.total_allocated)
    }
    data[:allocations] = allocations(month) if include_allocations
    data
  end

  def self.allocations(month)
    month.bucket_allocations.includes(:bucket).sort_by { |a| [ a.bucket.position, a.bucket.id ] }.map do |a|
      BucketAllocationSerializer.call(a)
    end
  end
end
