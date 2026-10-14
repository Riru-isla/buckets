FactoryBot.define do
  factory :user do
    household
    sequence(:email) { |n| "user#{n}@example.test" }
    password { "password123" }
    sequence(:display_name) { |n| "User #{n}" }
    role { :member }

    trait :owner do
      role { :owner }
    end
  end
end
