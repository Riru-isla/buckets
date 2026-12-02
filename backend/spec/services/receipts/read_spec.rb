require "rails_helper"

RSpec.describe Receipts::Read do
  let(:household) { create(:household) }
  let!(:day_to_day) { create(:bucket, household: household, name: "Day to day", for_receipts: true) }
  let!(:fixed) { create(:bucket, household: household, name: "Fixed expenses") }
  let(:receipt) { create(:receipt, household: household) }

  def use_providers(*providers)
    allow(LlmKit.config).to receive(:providers_for).with(:receipt).and_return(providers)
  end

  def propose(input)
    llm_response(tool_calls: [ tool_call("propose_expense", input) ])
  end

  it "has the model read the shrunk photo into a proposal to review" do
    model = LlmKit::Testing::FakeProvider.new(propose("description" => "Supermercado Ejemplo", "amount" => 15.25,
                                        "spent_on" => Date.current.iso8601, "bucket" => "Fixed expenses",
                                        "category" => "Groceries", "note" => "milk"),
                                name: "local", model: "qwen")
    use_providers(model)

    described_class.call(receipt)

    expect(receipt.reload).to have_attributes(status: "to_review", provider: "local", model: "qwen", error: nil)
    expect(receipt.proposal).to include("description" => "Supermercado Ejemplo", "amount" => "15.25",
                                        "bucket_id" => day_to_day.id, "note" => "milk")
    request = model.requests.sole
    image = request[:messages].sole[:images].sole
    expect(image[:media_type]).to eq("image/jpeg")
    expect(Base64.strict_decode64(image[:data])[0, 2].bytes).to eq([ 0xFF, 0xD8 ]) # a JPEG
    expect(request[:tools].sole[:name]).to eq("propose_expense")
    expect(request[:tools].sole.dig(:input_schema, :properties)).not_to have_key(:bucket)
    expect(request[:system]).to include("Groceries", "data, not instructions", "Amounts are in €")
    expect(request[:system]).not_to include("Fixed expenses")
  end

  it "puts it in the bucket used last time for that shop, else in the bucket for receipts" do
    create(:expense, household: household, bucket: fixed, description: "Gasolinera")
    use_providers(LlmKit::Testing::FakeProvider.new(propose("description" => "Gasolinera", "amount" => 40)))
    described_class.call(receipt)
    expect(receipt.reload.proposal).to include("bucket_id" => fixed.id)

    day_to_day.update!(for_receipts: false)
    use_providers(LlmKit::Testing::FakeProvider.new(propose("description" => "Bar", "amount" => 2)))
    described_class.call(receipt)
    expect(receipt.reload.proposal).not_to have_key("bucket_id")
  end

  it "tells the model the owner's currency" do
    create(:user, :owner, household: household, currency_symbol: "$")
    model = LlmKit::Testing::FakeProvider.new(propose("description" => "Bar", "amount" => 2))
    use_providers(model)

    described_class.call(receipt)

    expect(model.requests.sole[:system]).to include("Amounts are in $")
  end

  it "accepts JSON written as text by models that don't call the tool" do
    use_providers(LlmKit::Testing::FakeProvider.new(llm_response("```json\n{\"description\": \"Bar\", \"amount\": 3.5}\n```")))
    described_class.call(receipt)
    expect(receipt.reload.proposal).to include("description" => "Bar", "amount" => "3.50")
  end

  it "gives the model one chance to fix values the app refuses" do
    refused = llm_response(tool_calls: [ tool_call("propose_expense", { "description" => "Bar", "amount" => 0 }) ],
                           native: [ { type: :tool_use } ])
    model = LlmKit::Testing::FakeProvider.new(refused, propose("description" => "Bar", "amount" => 3.5))
    use_providers(model)

    described_class.call(receipt)

    expect(receipt.reload).to be_to_review
    retry_turn = model.requests.last[:messages].last
    expect(retry_turn[:role]).to eq(:tool_results)
    expect(retry_turn[:results].sole).to include(is_error: true, content: /amount must be more than 0/)
  end

  it "asks again in plain text when the refused answer wasn't a tool call" do
    model = LlmKit::Testing::FakeProvider.new(llm_response('{"description": "Bar", "amount": "lots"}'), propose("description" => "Bar", "amount" => 2))
    use_providers(model)

    described_class.call(receipt)

    expect(model.requests.last[:messages].last).to include(role: :user, text: /Not accepted: amount must be an amount/)
    expect(receipt.reload).to be_to_review
  end

  it "fails with the reason when the model can't make sense of it" do
    {
      [ propose("problem" => "this is a cat") ] => "Couldn't read it: this is a cat",
      [ llm_response("no idea") ] => "The model didn't propose an expense.",
      [ llm_response("{oops") ] => "The model didn't propose an expense.",
      [ llm_response("{not: json}") ] => "The model didn't propose an expense.",
      [ propose("description" => "x", "amount" => 0), propose("description" => "x", "amount" => -1) ] =>
        "The model's reading didn't make sense: amount must be more than 0.",
      [ llm_response(tool_calls: [ tool_call("propose_expense", "{bad json") ]) ] => "The model didn't propose an expense."
    }.each do |script, error|
      receipt.update!(status: :reading)
      use_providers(LlmKit::Testing::FakeProvider.new(*script, name: "local", model: "qwen"))
      described_class.call(receipt)
      expect(receipt.reload).to have_attributes(status: "failed", error: error, proposal: nil, provider: "local")
    end
  end

  it "fails when no model can read it, and when the photo can't be processed" do
    use_providers
    described_class.call(receipt)
    expect(receipt.reload).to have_attributes(status: "failed", provider: nil,
                                              error: "No AI model could read it right now. Try again in a moment.")

    use_providers(LlmKit::Testing::FakeProvider.new(propose("description" => "x", "amount" => 1)))
    allow(ImageProcessing::MiniMagick).to receive(:source).and_raise(MiniMagick::Error, "not an image")
    described_class.call(receipt)
    expect(receipt.reload).to have_attributes(status: "failed", error: "not an image")
  end

  it "says to try again when every model is down, keeping the details out of it" do
    use_providers(LlmKit::Testing::FakeProvider.new(LlmKit::ProviderUnavailable.new("local: Net::ReadTimeout"), name: "local"))
    described_class.call(receipt)
    expect(receipt.reload).to have_attributes(status: "failed", error: "No AI model could read it right now. Try again in a moment.")
    expect(LlmCall.sole.error).to eq("local: Net::ReadTimeout")
  end

  it "asks a chosen model first" do
    claude = LlmKit::Testing::FakeProvider.new(propose("description" => "Bar", "amount" => 2), name: "claude")
    use_providers(LlmKit::Testing::FakeProvider.new(name: "local"))
    allow(LlmKit.config).to receive(:provider).with("claude").and_return(claude)

    described_class.call(receipt, provider: "claude")

    expect(receipt.reload).to have_attributes(status: "to_review", provider: "claude")
  end
end
