FactoryBot.define do
  factory :expense do
    household { association :household, strategy: :create } # needs its open month
    month { household.current_month! }
    bucket { association :bucket, household: household }
    category { association :category, household: household }
    sequence(:description) { |n| "Shop #{n}" }
    amount { "25.00" }
    status { :confirmed }
    spent_on { Date.current }

    trait :expected do
      status { :expected }
      spent_on { nil }
    end
  end
end
