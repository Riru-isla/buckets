# Opaque, long-lived token used to obtain new access JWTs.
# Only a SHA256 digest is stored; the raw token is returned to the client once.
class RefreshToken < ApplicationRecord
  TTL = 30.days

  belongs_to :user

  scope :active, -> { where(revoked_at: nil).where("expires_at > ?", Time.current) }

  # Returns [record, raw_token]
  def self.issue_for(user)
    raw = SecureRandom.urlsafe_base64(48)
    record = create!(user: user, token_digest: digest(raw), expires_at: TTL.from_now)
    [ record, raw ]
  end

  def self.find_active(raw)
    return if raw.blank?

    active.find_by(token_digest: digest(raw))
  end

  def self.digest(raw)
    OpenSSL::Digest::SHA256.hexdigest(raw)
  end

  def revoke!
    update!(revoked_at: Time.current)
  end
end
