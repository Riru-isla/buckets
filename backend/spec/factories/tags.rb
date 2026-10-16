FactoryBot.define do
  factory :tag do
    household
    sequence(:name) { |n| "tag#{n}" }
  end
end
