FactoryBot.define do
  factory :income_entry do
    month
    income_source { association :income_source, household: month.household }
    expected_amount { "2000.00" }
  end
end
