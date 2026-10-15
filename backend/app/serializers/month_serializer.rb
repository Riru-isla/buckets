module MonthSerializer
  def self.call(month, include_details: true)
    data = {
      id: month.id,
      year: month.starts_on.year,
      month: month.starts_on.month,
      starts_on: month.starts_on.iso8601,
      ends_on: month.ends_on.iso8601,
      status: month.status,
      needs_closing: month.needs_closing?,
      expected_income: Money.format(month.expected_income),
      real_income: Money.format(month.real_income),
      total_allocated: Money.format(month.total_allocated),
      unallocated: Money.format(month.unallocated)
    }
    if include_details
      data[:income_entries] = ordered(month.income_entries.includes(:income_source), &:income_source)
                              .map { |e| IncomeEntrySerializer.call(e) }
      data[:allocations] = ordered(month.bucket_allocations.includes(:bucket), &:bucket)
                           .map { |a| BucketAllocationSerializer.call(a) }
    end
    data
  end

  def self.ordered(records, &owner)
    records.sort_by { |r| [ owner.call(r).position, owner.call(r).id ] }
  end
end
