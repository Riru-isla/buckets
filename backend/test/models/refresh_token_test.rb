require "test_helper"

class RefreshTokenTest < ActiveSupport::TestCase
  test "stores only a digest and finds active tokens by raw value" do
    record, raw = RefreshToken.issue_for(users(:owner))

    assert_not_equal raw, record.token_digest
    assert_equal record, RefreshToken.find_active(raw)
  end

  test "revoked and expired tokens are not active" do
    revoked, revoked_raw = RefreshToken.issue_for(users(:owner))
    revoked.revoke!
    expired, expired_raw = RefreshToken.issue_for(users(:owner))
    expired.update!(expires_at: 1.minute.ago)

    assert_nil RefreshToken.find_active(revoked_raw)
    assert_nil RefreshToken.find_active(expired_raw)
  end
end
