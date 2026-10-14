require "rails_helper"

RSpec.describe "GET /api/v1/health" do
  it "is public" do
    get "/api/v1/health"
    expect(response).to have_http_status(:ok)
    expect(json).to include("status" => "ok", "api_version" => "v1")
  end
end
