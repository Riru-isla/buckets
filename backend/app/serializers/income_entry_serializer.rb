module IncomeEntrySerializer
  def self.call(entry)
    {
      id: entry.id,
      month_id: entry.month_id,
      income_source_id: entry.income_source_id,
      income_source_name: entry.income_source.name,
      expected_amount: Money.format(entry.expected_amount),
      real_amount: (Money.format(entry.real_amount) if entry.received?),
      difference: (Money.format(entry.difference) if entry.received?)
    }
  end
end
