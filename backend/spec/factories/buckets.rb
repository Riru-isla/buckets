FactoryBot.define do
  factory :bucket do
    household
    sequence(:name) { |n| "Bucket #{n}" }
    kind { :spending }
    monthly_amount { "500.00" }

    trait :savings do
      kind { :savings }
    end
  end
end
