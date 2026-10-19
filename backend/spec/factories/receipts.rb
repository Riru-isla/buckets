FactoryBot.define do
  factory :receipt do
    household
    photo { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/receipt.png"), "image/png") }

    trait :to_review do
      status { :to_review }
      proposal { { "description" => "Supermercado Ejemplo", "amount" => "15.25", "spent_on" => "2026-10-14" } }
      provider { "local" }
      model { "qwen" }
    end
  end
end
