require "rails_helper"

# config/llm.yml and config/initializers/llm_kit.rb: the test providers are
# fake hosts, and every call made through LlmKit::Client lands in llm_calls.
# The gem's own behaviour (adapters, fallback, tool loop) is tested in llm_kit.
RSpec.describe "llm_kit setup" do
  let(:household) { create(:household) }

  it "reads the providers from config/llm.yml, skipping unconfigured ones" do
    expect(LlmKit.config.providers_for(:chat).map(&:name)).to eq(%w[claude kimi local])
    expect(LlmKit.config.providers_for(:chat).map(&:class))
      .to eq([ LlmKit::Providers::Anthropic, LlmKit::Providers::OpenaiCompatible, LlmKit::Providers::OpenaiCompatible ])
    expect(LlmKit.config.choices_for(:chat).map(&:name)).to eq(%w[claude kimi local claude_haiku])
  end

  it "has its own order for reading receipts" do
    expect(LlmKit.config.providers_for(:receipt).map(&:name)).to eq(%w[local claude])
  end

  it "logs each call's metadata in llm_calls, falling back to the next provider" do
    # A rejected request (400) also falls back, without the SDK's retry on outages.
    stub_request(:post, %r{\Ahttps://api\.anthropic\.com/v1/messages}).to_return(
      status: 400, headers: { "Content-Type" => "application/json" },
      body: { type: "error", error: { type: "invalid_request_error", message: "bad" } }.to_json
    )
    stub_request(:post, "https://kimi.example.test/v1/chat/completions").to_return(
      status: 200, headers: { "Content-Type" => "application/json" },
      body: { model: "kimi-test", choices: [ { message: { content: "Hola" }, finish_reason: "stop" } ],
              usage: { prompt_tokens: 50, completion_tokens: 3 } }.to_json
    )

    reply = LlmKit::Client.new(task: :chat, context: household).run do |provider|
      provider.chat(system: "s", messages: [ { role: :user, text: "How much is left?" } ])
    end

    expect(reply.text).to eq("Hola")
    expect(LlmCall.order(:id).pluck(:household_id, :task, :provider, :status))
      .to eq([ [ household.id, "chat", "claude", "error" ], [ household.id, "chat", "kimi", "success" ] ])
    expect(LlmCall.last).to have_attributes(model: "kimi-test", input_tokens: 50, output_tokens: 3, error: nil)
  end

  it "offers scripted providers to specs" do
    provider = LlmKit::Testing::FakeProvider.new(llm_response(tool_calls: [ tool_call("get_month") ]), llm_response("500 €"))

    reply = LlmKit::ToolLoop.new(system: "s", tools: []).run(provider, [ { role: :user, text: "?" } ]) { { content: "{}" } }

    expect(reply.text).to eq("500 €")
  end
end
