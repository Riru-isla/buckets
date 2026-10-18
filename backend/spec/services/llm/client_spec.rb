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

  it "falls back when a provider rejects the request (e.g. no credit left)" do
    claude = FakeLlmProvider.new(Llm::RequestRejected.new("claude: credit balance is too low"), name: "claude")
    kimi = FakeLlmProvider.new(llm_response("Hola"), name: "kimi")
    use_providers(claude, kimi)

    expect(client.run { |provider| provider.chat(**question) }.text).to eq("Hola")
    expect(LlmCall.order(:id).pluck(:provider, :status, :error))
      .to eq([ [ "claude", "error", "claude: credit balance is too low" ], [ "kimi", "success", nil ] ])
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

  it "asks a preferred provider first, keeping the others as fallbacks" do
    claude = FakeLlmProvider.new(llm_response("Hi", model: "claude-opus-5-5"), name: "claude")
    gemini = FakeLlmProvider.new(Llm::ProviderUnavailable.new("gemini: HTTP 429"), name: "gemini")
    local = FakeLlmProvider.new(name: "local")
    use_providers(claude, gemini, local)

    answer = described_class.new(task: :chat, household: household, prefer: "gemini").run { it.chat(**question) }

    expect(answer.model).to eq("claude-opus-5-5")
    expect(LlmCall.order(:id).pluck(:provider)).to eq(%w[gemini claude])
    expect(local.requests).to be_empty
  end

  it "can be asked to use a configured provider outside the task's order first" do
    haiku = FakeLlmProvider.new(llm_response("Hi", model: "claude-haiku-5-5"), name: "claude_haiku")
    claude = FakeLlmProvider.new(name: "claude")
    use_providers(claude)
    allow(Llm::Config).to receive(:provider).with("claude_haiku").and_return(haiku)

    answer = described_class.new(task: :chat, prefer: "claude_haiku").run { it.chat(**question) }

    expect(answer.model).to eq("claude-haiku-5-5")
    expect(claude.requests).to be_empty
  end

  it "refuses a preferred provider the task can't use" do
    use_providers(FakeLlmProvider.new(name: "claude"))
    expect { described_class.new(task: :chat, prefer: "gemini").run { it.chat(**question) } }
      .to raise_error(Llm::UnknownProvider, "gemini is not available for chat")
  end

  it "exposes the provider's name and model to the block" do
    use_providers(FakeLlmProvider.new(name: "claude", model: "claude-opus-5-5"))
    expect(client.run { |provider| [ provider.name, provider.model ] }).to eq([ "claude", "claude-opus-5-5" ])
  end
end
