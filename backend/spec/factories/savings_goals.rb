FactoryBot.define do
  factory :savings_goal do
    household
    sequence(:name) { |n| "Goal #{n}" }
    amount { "0.00" }
  end
end
