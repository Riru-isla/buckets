FactoryBot.define do
  # Households open their current month automatically; use this factory for
  # extra (usually closed, past) months.
  factory :month do
    household
    starts_on { 1.month.ago.to_date.beginning_of_month }
    opened_on { starts_on }
    status { :closed }
    closed_at { Time.current }
  end
end
