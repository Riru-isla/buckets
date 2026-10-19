require "rails_helper"

RSpec.describe ReadReceiptJob do
  it "reads the receipt, with the chosen model if any" do
    receipt = create(:receipt)
    allow(Receipts::Read).to receive(:call)

    described_class.perform_now(receipt, "claude")

    expect(Receipts::Read).to have_received(:call).with(receipt, provider: "claude")
  end
end
