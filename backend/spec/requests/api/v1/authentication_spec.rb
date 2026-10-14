require "rails_helper"

RSpec.describe "Authentication on protected endpoints" do
  let(:user) { create(:user) }

  it "rejects a missing token" do
    get "/api/v1/me"
    expect(response).to have_http_status(:unauthorized)
    expect(json["error"]).to eq("code" => "unauthorized", "message" => "Missing or invalid access token")
  end

  it "rejects a malformed token" do
    get "/api/v1/me", headers: { "Authorization" => "Bearer not-a-jwt" }
    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects an expired token" do
    get "/api/v1/me", headers: { "Authorization" => "Bearer #{Auth::AccessToken.encode(user, now: 1.hour.ago)}" }
    expect(response).to have_http_status(:unauthorized)
  end

  it "rejects a token for a user that no longer exists" do
    headers = auth_headers(user)
    user.destroy!
    get "/api/v1/me", headers: headers
    expect(response).to have_http_status(:unauthorized)
  end
end
