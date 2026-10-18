require "rails_helper"

RSpec.describe Assistant::Transcript do
  let(:household) { create(:household) }
  let(:path) { Rails.root.join(described_class::PATH) }
  let(:history) { [ { role: "user", content: "How much?" } ] }
  let(:reply) { Assistant::Chat::Reply.new(text: "40 € more", provider: "local", model: "qwen") }

  before { allow(File).to receive(:open).and_call_original }

  def record
    transcript = described_class.new(household: household, history: history)
    transcript.tool("local", { name: "get_month", input: { "month_id" => 1 } }, { content: "x" * 5_000, is_error: false })
    transcript.answer(reply)
  end

  it "is only on in development with LLM_TRANSCRIPTS=1" do
    stub_const("ENV", ENV.to_h.merge("LLM_TRANSCRIPTS" => "1"))
    expect(described_class.enabled?).to be(false)

    allow(Rails.env).to receive(:development?).and_return(true)
    expect(described_class.enabled?).to be(true)

    stub_const("ENV", ENV.to_h.merge("LLM_TRANSCRIPTS" => "0"))
    expect(described_class.enabled?).to be(false)
  end

  it "writes nothing when off" do
    record
    expect(File).not_to have_received(:open).with(path, "a")
  end

  it "appends the question, tool calls and answer as one JSON line when on" do
    allow(described_class).to receive(:enabled?).and_return(true)
    file = StringIO.new
    allow(File).to receive(:open).with(path, "a").and_yield(file)

    record

    entry = JSON.parse(file.string)
    expect(entry).to include("household_id" => household.id, "history" => [ { "role" => "user", "content" => "How much?" } ],
                             "answer" => { "text" => "40 € more", "provider" => "local", "model" => "qwen",
                                                           "action" => nil })
    expect(entry["steps"].sole).to include("provider" => "local", "tool" => "get_month", "input" => { "month_id" => 1 },
                                           "is_error" => false)
    expect(entry["steps"].sole["result"].length).to eq(described_class::MAX_RESULT_CHARS)
  end
end
