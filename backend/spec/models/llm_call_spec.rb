require "rails_helper"

RSpec.describe LlmCall do
  it { is_expected.to belong_to(:household).optional }
  it { is_expected.to define_enum_for(:status).with_values(success: 0, error: 1) }
  it { is_expected.to validate_presence_of(:task) }
  it { is_expected.to validate_presence_of(:provider) }
  it { is_expected.to validate_presence_of(:latency_ms) }
  it { is_expected.to validate_length_of(:error).is_at_most(255) }
end

RSpec.describe LlmCall, ".record" do
  it "stores llm_kit's call metadata under the household passed as context" do
    household = create(:household)

    described_class.record({ task: "chat", provider: "local", model: "qwen", status: :success, latency_ms: 12,
                             input_tokens: 100, output_tokens: 20, error: nil, context: household })

    expect(described_class.sole).to have_attributes(household: household, task: "chat", provider: "local", status: "success")
  end
end
