# Amounts go over the wire as strings ("1000.00") so clients never round-trip
# through floating point.
module Money
  def self.format(amount)
    ActiveSupport::NumberHelper.number_to_rounded(amount || 0, precision: 2)
  end
end
