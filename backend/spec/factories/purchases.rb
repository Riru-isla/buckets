FactoryBot.define do
  factory :purchase do
    household { association :household, strategy: :create }
    category { association :category, household: household }
    sequence(:name) { |n| "Purchase #{n}" }
    total_amount { "1300.00" }
    started_on { Date.current }

    trait :monthly do
      monthly_amount { "200.00" }
      bucket { association :bucket, household: household }
    end
  end

  factory :purchase_payment do
    purchase
    source { :other }
    amount { "100.00" }
    paid_on { Date.current }
    description { "Payment" }
  end
end
