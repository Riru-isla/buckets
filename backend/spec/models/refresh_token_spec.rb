require "rails_helper"

RSpec.describe RefreshToken do
  let(:user) { create(:user) }

  it { is_expected.to belong_to(:user) }

  it "stores only a digest and finds active tokens by raw value" do
    record, raw = described_class.issue_for(user)

    expect(record.token_digest).not_to eq(raw)
    expect(described_class.find_active(raw)).to eq(record)
  end

  it "expires after 30 days" do
    record, = described_class.issue_for(user)
    expect(record.expires_at).to be_within(1.minute).of(30.days.from_now)
  end

  it "does not find revoked tokens" do
    record, raw = described_class.issue_for(user)
    record.revoke!
    expect(described_class.find_active(raw)).to be_nil
  end

  it "does not find expired tokens" do
    record, raw = described_class.issue_for(user)
    record.update!(expires_at: 1.minute.ago)
    expect(described_class.find_active(raw)).to be_nil
  end

  it "returns nil for blank input" do
    expect(described_class.find_active(nil)).to be_nil
    expect(described_class.find_active("")).to be_nil
  end
end
