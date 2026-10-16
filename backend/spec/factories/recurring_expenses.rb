FactoryBot.define do
  factory :recurring_expense do
    household
    bucket { association :bucket, household: household }
    category { association :category, household: household }
    description { "Netflix" }
    amount { "10.00" }
  end
end
