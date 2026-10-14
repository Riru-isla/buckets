FactoryBot.define do
  factory :bucket_allocation do
    month
    bucket { association :bucket, household: month.household }
    amount { "100.00" }
  end
end
