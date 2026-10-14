module Auth
  # Issues the access + refresh token pair returned by register/login/refresh.
  module TokenPair
    def self.issue(user)
      _record, refresh = RefreshToken.issue_for(user)
      {
        access_token: AccessToken.encode(user),
        token_type: "Bearer",
        expires_in: AccessToken::TTL.to_i,
        refresh_token: refresh
      }
    end
  end
end
