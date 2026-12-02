require "rails_helper"

RSpec.describe Assistant::Chat do
  let(:household) { create(:household) }
  let(:user) { create(:user, household: household) }
  let(:history) do
    [ { role: "user", content: "Hi" }, { role: "assistant", content: "Hello!" }, { role: "user", content: "How many months?" } ]
  end

  def ask(*script)
    provider = LlmKit::Testing::FakeProvider.new(*script, name: "claude")
    allow(LlmKit.config).to receive(:providers_for).with(:chat).and_return([ provider ])
    [ described_class.call(household: household, user: user, history: history), provider ]
  end

  it "answers directly, sending the history as plain text with the system prompt and tools" do
    reply, provider = ask(llm_response("Hola", model: "claude-opus-5-5"))

    expect(reply).to eq(described_class::Reply.new(text: "Hola", provider: "claude", model: "claude-opus-5-5"))
    request = provider.requests.sole
    expect(request[:messages]).to eq([ { role: :user, text: "Hi" }, { role: :assistant, text: "Hello!" },
                                       { role: :user, text: "How many months?" } ])
    expect(request[:system]).to include("Buckets")
    expect(request[:tools]).to eq(Assistant::Tools::DEFINITIONS)
    expect(request[:allow_tools]).to be(true)
  end

  it "runs the tools the model asks for and sends back the results with the native turn" do
    native = [ { type: :tool_use, id: "t1" } ]
    _reply, provider = ask(
      llm_response("Checking", tool_calls: [ tool_call("list_months", {}, id: "t1"), tool_call("nope", {}, id: "t2") ],
                               native: native),
      llm_response("You have 1 month.")
    )

    messages = provider.requests.last[:messages]
    expect(messages[3]).to eq(role: :assistant, text: "Checking", native: native,
                              tool_calls: [ tool_call("list_months", {}, id: "t1"), tool_call("nope", {}, id: "t2") ])
    results = messages[4][:results]
    expect(messages[4][:role]).to eq(:tool_results)
    expect(results.map { [ it[:id], it[:is_error] ] }).to eq([ [ "t1", false ], [ "t2", true ] ])
    expect(JSON.parse(results.first[:content])["data"].first["id"]).to eq(household.current_month!.id)
  end

  it "stops offering tools after the maximum number of rounds" do
    looping = Array.new(described_class::MAX_TOOL_ROUNDS) { llm_response(tool_calls: [ tool_call("list_months") ]) }
    reply, provider = ask(*looping, llm_response("Final", tool_calls: [ tool_call("list_months") ]))

    expect(reply.text).to eq("Final")
    expect(provider.requests.map { it[:allow_tools] }).to eq([ true ] * described_class::MAX_TOOL_ROUNDS + [ false ])
  end

  it "asks the chosen provider first" do
    claude = LlmKit::Testing::FakeProvider.new(name: "claude")
    gemini = LlmKit::Testing::FakeProvider.new(llm_response("Hola"), name: "gemini")
    allow(LlmKit.config).to receive(:providers_for).with(:chat).and_return([ claude, gemini ])

    reply = described_class.call(household: household, user: user, history: history, provider: "gemini")

    expect(reply.provider).to eq("gemini")
    expect(claude.requests).to be_empty
  end

  it "returns the form to prefill, without sending it to the model" do
    reply, provider = ask(
      llm_response(tool_calls: [ tool_call("prefill_purchase_form", { "name" => "Xbox", "total_amount" => 1500 }) ]),
      llm_response("Done: check the form and click Save.")
    )

    expect(reply.action).to include(type: "prefill", form: "purchase", values: include(name: "Xbox"))
    tool_result = provider.requests.last[:messages].last[:results].sole
    expect(tool_result.keys).to contain_exactly(:id, :content, :is_error)
    expect(JSON.parse(tool_result[:content]).dig("data", "note")).to include("Nothing is saved")
  end

  it "forgets a prefill from a provider that failed halfway" do
    claude = LlmKit::Testing::FakeProvider.new(
      llm_response(tool_calls: [ tool_call("prefill_purchase_form", { "name" => "Xbox", "total_amount" => 1500 }) ]),
      LlmKit::ProviderUnavailable.new("down"), name: "claude"
    )
    gemini = LlmKit::Testing::FakeProvider.new(llm_response("Which purchase?"), name: "gemini")
    allow(LlmKit.config).to receive(:providers_for).with(:chat).and_return([ claude, gemini ])

    reply = described_class.call(household: household, user: user, history: history)

    expect(reply).to have_attributes(provider: "gemini", action: nil)
  end

  it "replies politely to refusals and empty answers" do
    expect(ask(llm_response("", stop: :refusal)).first.text).to eq("I can't help with that request.")
    expect(ask(llm_response("  ")).first.text).to start_with("Sorry, I couldn't put an answer together.")
  end
end
