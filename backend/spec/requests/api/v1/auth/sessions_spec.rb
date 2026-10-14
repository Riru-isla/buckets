require "rails_helper"

RSpec.describe "Auth sessions" do
  let!(:user) { create(:user, email: "alex@example.test", password: "password123") }

  describe "POST /api/v1/auth/login" do
    it "returns tokens that work on protected endpoints (email is case-insensitive)" do
      post "/api/v1/auth/login", params: { email: "ALEX@example.test", password: "password123" }, as: :json
      expect(response).to have_http_status(:ok)

      get "/api/v1/me", headers: { "Authorization" => "Bearer #{json['access_token']}" }
      expect(response).to have_http_status(:ok)
      expect(json.dig("user", "email")).to eq("alex@example.test")
    end

    it "rejects a wrong password" do
      post "/api/v1/auth/login", params: { email: "alex@example.test", password: "wrong-pass" }, as: :json
      expect(response).to have_http_status(:unauthorized)
      expect(json.dig("error", "code")).to eq("invalid_credentials")
    end

    it "rejects an unknown email" do
      post "/api/v1/auth/login", params: { email: "nobody@example.test", password: "password123" }, as: :json
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "POST /api/v1/auth/refresh" do
    it "rotates the refresh token; the old one cannot be reused" do
      _record, raw = RefreshToken.issue_for(user)

      post "/api/v1/auth/refresh", params: { refresh_token: raw }, as: :json
      expect(response).to have_http_status(:ok)
      new_refresh = json["refresh_token"]
      expect(new_refresh).not_to eq(raw)

      post "/api/v1/auth/refresh", params: { refresh_token: raw }, as: :json
      expect(response).to have_http_status(:unauthorized)
      expect(json.dig("error", "code")).to eq("invalid_refresh_token")

      post "/api/v1/auth/refresh", params: { refresh_token: new_refresh }, as: :json
      expect(response).to have_http_status(:ok)
    end
  end

  describe "DELETE /api/v1/auth/logout" do
    it "revokes the caller's refresh token" do
      _record, raw = RefreshToken.issue_for(user)

      delete "/api/v1/auth/logout", params: { refresh_token: raw }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:no_content)
      expect(RefreshToken.find_active(raw)).to be_nil
    end

    it "cannot revoke another user's refresh token" do
      _record, raw = RefreshToken.issue_for(create(:user))

      delete "/api/v1/auth/logout", params: { refresh_token: raw }, headers: auth_headers(user), as: :json
      expect(RefreshToken.find_active(raw)).to be_present
    end

    it "succeeds quietly for an unknown refresh token" do
      delete "/api/v1/auth/logout", params: { refresh_token: "unknown" }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:no_content)
    end

    it "requires authentication" do
      delete "/api/v1/auth/logout", params: { refresh_token: "x" }, as: :json
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
