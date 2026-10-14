require "rails_helper"

RSpec.describe User do
  subject(:user) { build(:user) }

  it { is_expected.to belong_to(:household) }
  it { is_expected.to have_many(:refresh_tokens).dependent(:delete_all) }
  it { is_expected.to have_secure_password }
  it { is_expected.to validate_presence_of(:display_name) }
  it { is_expected.to validate_length_of(:display_name).is_at_most(50) }
  it { is_expected.to define_enum_for(:role).with_values(owner: 0, member: 1) }

  it "normalizes email" do
    user.email = "  Alex@Example.TEST "
    expect(user.email).to eq("alex@example.test")
  end

  it "rejects an email already taken in a different case" do
    create(:user, email: "alex@example.test")
    user.email = "ALEX@example.test"
    expect(user).not_to be_valid
    expect(user.errors[:email]).to include("has already been taken")
  end

  it "rejects malformed emails" do
    user.email = "not-an-email"
    expect(user).not_to be_valid
  end

  it "requires passwords of at least 8 characters" do
    user.password = "short"
    expect(user).not_to be_valid
  end

  it "defaults the currency symbol to euro" do
    expect(described_class.new.currency_symbol).to eq("€")
  end

  it "only accepts known currency symbols" do
    user.currency_symbol = "BTC"
    expect(user).not_to be_valid
  end
end
