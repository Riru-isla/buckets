FactoryBot.define do
  factory :category do
    household
    sequence(:name) { |n| "Category #{n}" }
  end
end
