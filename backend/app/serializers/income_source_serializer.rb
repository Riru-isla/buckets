module IncomeSourceSerializer
  def self.call(source)
    {
      id: source.id,
      name: source.name,
      expected_amount: Money.format(source.expected_amount),
      position: source.position,
      archived: source.archived?
    }
  end
end
