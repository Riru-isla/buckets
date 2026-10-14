FactoryBot.define do
  factory :refresh_token do
    user
    token_digest { RefreshToken.digest(SecureRandom.hex) }
    expires_at { RefreshToken::TTL.from_now }
  end
end
