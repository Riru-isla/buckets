# Short-lived JWT sent as `Authorization: Bearer <token>` on every API request.
module Auth
  class AccessToken
    TTL = 15.minutes
    ALGORITHM = "HS256".freeze
    ISSUER = "buckets-api".freeze

    class InvalidToken < StandardError; end

    def self.encode(user, now: Time.current)
      payload = { sub: user.id, iat: now.to_i, exp: (now + TTL).to_i, iss: ISSUER }
      JWT.encode(payload, secret, ALGORITHM)
    end

    # Returns the user id from a valid token, raises InvalidToken otherwise.
    def self.decode(token)
      payload, = JWT.decode(token, secret, true, algorithm: ALGORITHM, iss: ISSUER, verify_iss: true)
      payload.fetch("sub")
    rescue JWT::DecodeError, KeyError => e
      raise InvalidToken, e.message
    end

    def self.secret
      Rails.application.secret_key_base
    end
  end
end
