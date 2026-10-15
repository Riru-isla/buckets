FactoryBot.define do
  factory :income_source do
    household
    sequence(:name) { |n| "Income #{n}" }
    expected_amount { "2000.00" }
  end
end
