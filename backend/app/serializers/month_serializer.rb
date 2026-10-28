module MonthSerializer
  def self.call(month, include_details: true)
    data = {
      id: month.id,
      year: month.starts_on.year,
      month: month.starts_on.month,
      starts_on: month.starts_on.iso8601,
      # When it actually started (its paycheck arrived): may be before the 1st.
      opened_on: month.opened_on.iso8601,
      ends_on: month.ends_on.iso8601,
      status: month.status,
      needs_closing: month.needs_closing?,
      expected_income: Money.format(month.expected_income),
      real_income: Money.format(month.real_income),
      total_allocated: Money.format(month.total_allocated),
      unallocated: Money.format(month.unallocated),
      total_spent: Money.format(month.total_spent),
      total_expected_expenses: Money.format(month.total_expected_expenses),
      left_to_spend: Money.format(month.left_to_spend)
    }
    data.merge!(details(month)) if include_details
    data
  end

  def self.details(month)
    totals = month.expenses.group(:bucket_id, :status).sum(:amount)
    {
      income_entries: ordered(month.income_entries.includes(:income_source), &:income_source)
                      .map { |e| IncomeEntrySerializer.call(e) },
      allocations: ordered(month.bucket_allocations.includes(:bucket, :month), &:bucket).map do |a|
        BucketAllocationSerializer.call(a, spent: totals.fetch([ a.bucket_id, "confirmed" ], 0),
                                           expected: totals.fetch([ a.bucket_id, "expected" ], 0))
      end
    }
  end

  def self.ordered(records, &owner)
    records.sort_by { |r| [ owner.call(r).position, owner.call(r).id ] }
  end
end
