require "rails_helper"

RSpec.describe "Auth rate limiting" do
  it "blocks the 11th login attempt within 3 minutes" do
    10.times { post "/api/v1/auth/login", params: { email: "x@example.test", password: "wrong-pass" }, as: :json }
    expect(response).to have_http_status(:unauthorized)

    post "/api/v1/auth/login", params: { email: "x@example.test", password: "wrong-pass" }, as: :json
    expect(response).to have_http_status(:too_many_requests)
    expect(json["error"]).to eq("code" => "rate_limited", "message" => "Too many attempts, try again later")
  end

  it "allows attempts again after the window" do
    11.times { post "/api/v1/auth/login", params: { email: "x@example.test", password: "wrong-pass" }, as: :json }

    travel 4.minutes do
      post "/api/v1/auth/login", params: { email: "x@example.test", password: "wrong-pass" }, as: :json
      expect(response).to have_http_status(:unauthorized)
    end
  end

  it "blocks the 11th registration within 3 minutes" do
    11.times do |i|
      post "/api/v1/auth/register", params: { email: "u#{i}@example.test", password: "password123", display_name: "U" },
                                    as: :json
    end
    expect(response).to have_http_status(:too_many_requests)
    expect(User.count).to eq(10)
  end
end
