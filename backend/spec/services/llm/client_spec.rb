require "rails_helper"

RSpec.describe Llm::Client do
  let(:household) { create(:household) }
  let(:client) { described_class.new(task: :chat, household: household) }
  let(:question) { { system: "s", messages: [ { role: :user, text: "Hi" } ] } }

  def use_providers(*providers)
    allow(Llm::Config).to receive(:providers_for).with(:chat).and_return(providers)
  end

  it "answers with the first provider and logs the call, without content" do
    claude = FakeLlmProvider.new(llm_response("Hello", model: "claude-opus-5-5"), name: "claude", model: "claude-opus-5-5")
    use_providers(claude)

    answer = client.run { |provider| provider.chat(**question) }

    expect(answer.text).to eq("Hello")
    expect(LlmCall.sole).to have_attributes(household: household, task: "chat", provider: "claude", model: "claude-opus-5-5",
                                            status: "success", input_tokens: 100, output_tokens: 20, error: nil)
    expect(LlmCall.sole.latency_ms).to be >= 0
  end

  it "falls back to the next provider when one is unavailable, logging both" do
    claude = FakeLlmProvider.new(Llm::ProviderUnavailable.new("claude: HTTP 529"), name: "claude")
    kimi = FakeLlmProvider.new(llm_response("Hola"), name: "kimi", model: "kimi-test")
    use_providers(claude, kimi)

    expect(client.run { |provider| provider.chat(**question) }.text).to eq("Hola")
    expect(LlmCall.order(:id).pluck(:provider, :status, :error))
      .to eq([ [ "claude", "error", "claude: HTTP 529" ], [ "kimi", "success", nil ] ])
  end

  it "restarts the whole block on the next provider when one fails halfway" do
    claude = FakeLlmProvider.new(llm_response("step 1"), Llm::ProviderUnavailable.new("down"), name: "claude")
    kimi = FakeLlmProvider.new(llm_response("step 1"), llm_response("step 2"), name: "kimi")
    use_providers(claude, kimi)

    result = client.run { |provider| [ provider.chat(**question), provider.chat(**question) ].map(&:text) }

    expect(result).to eq([ "step 1", "step 2" ])
    expect(kimi.requests.size).to eq(2)
  end

  it "does not fall back when the request itself is rejected" do
    claude = FakeLlmProvider.new(Llm::RequestRejected.new("bad"), name: "claude")
    kimi = FakeLlmProvider.new(llm_response("never"), name: "kimi")
    use_providers(claude, kimi)

    expect { client.run { |provider| provider.chat(**question) } }.to raise_error(Llm::RequestRejected)
    expect(kimi.requests).to be_empty
  end

  it "says when every provider failed" do
    use_providers(FakeLlmProvider.new(Llm::ProviderUnavailable.new("a down"), name: "a"),
                  FakeLlmProvider.new(Llm::ProviderUnavailable.new("b down"), name: "b"))
    expect { client.run { |provider| provider.chat(**question) } }
      .to raise_error(Llm::AllProvidersFailed, "a down; b down")
  end

  it "says when no provider is configured" do
    use_providers
    expect { client.run { |provider| provider.chat(**question) } }.to raise_error(Llm::NotConfigured, /chat/)
  end

  it "exposes the provider's name and model to the block" do
    use_providers(FakeLlmProvider.new(name: "claude", model: "claude-opus-5-5"))
    expect(client.run { |provider| [ provider.name, provider.model ] }).to eq([ "claude", "claude-opus-5-5" ])
  end
end
