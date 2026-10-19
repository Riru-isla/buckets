require "rails_helper"

RSpec.describe Llm::Config do
  it "lists a task's configured providers in order, skipping unconfigured ones" do
    providers = described_class.providers_for(:chat)

    expect(providers.map(&:name)).to eq(%w[claude kimi local])
    expect(providers.map(&:class)).to eq([ Llm::Providers::Anthropic, Llm::Providers::OpenaiCompatible,
                                           Llm::Providers::OpenaiCompatible ])
    expect(providers.first.model).to eq("claude-opus-5-5")
  end

  it "offers every configured provider as a choice: the task's order first, then the rest" do
    expect(described_class.choices_for(:chat).map(&:name)).to eq(%w[claude kimi local claude_haiku])
    expect(described_class.choices_for(:unknown).map(&:name)).to eq(%w[claude claude_haiku kimi local])
  end

  it "has its own order for reading receipts" do
    expect(described_class.providers_for(:receipt).map(&:name)).to eq(%w[local claude])
  end

  it "returns nothing for unknown tasks and providers" do
    expect(described_class.providers_for(:unknown)).to eq([])
    expect(described_class.provider("nope")).to be_nil
  end

  it "needs a model, and a key unless the provider says it doesn't" do
    expect(described_class.configured?({ model: "m", api_key: "k" })).to be(true)
    expect(described_class.configured?({ model: "m", requires_key: false })).to be(true)
    expect(described_class.configured?({ model: "m" })).to be(false)
    expect(described_class.configured?({ model: "", api_key: "k" })).to be(false)
  end
end
