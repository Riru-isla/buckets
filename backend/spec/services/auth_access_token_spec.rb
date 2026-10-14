require "rails_helper"

RSpec.describe Auth::AccessToken do
  let(:user) { create(:user) }

  it "round-trips the user id" do
    expect(described_class.decode(described_class.encode(user))).to eq(user.id)
  end

  it "rejects expired tokens" do
    token = described_class.encode(user, now: 16.minutes.ago)
    expect { described_class.decode(token) }.to raise_error(described_class::InvalidToken)
  end

  it "rejects tokens signed with another secret" do
    token = JWT.encode({ sub: user.id, exp: 1.hour.from_now.to_i, iss: "buckets-api" }, "other-secret", "HS256")
    expect { described_class.decode(token) }.to raise_error(described_class::InvalidToken)
  end

  it "rejects tokens from another issuer" do
    token = JWT.encode({ sub: user.id, exp: 1.hour.from_now.to_i, iss: "someone-else" }, described_class.secret, "HS256")
    expect { described_class.decode(token) }.to raise_error(described_class::InvalidToken)
  end

  it "rejects garbage" do
    expect { described_class.decode("garbage") }.to raise_error(described_class::InvalidToken)
  end
end
