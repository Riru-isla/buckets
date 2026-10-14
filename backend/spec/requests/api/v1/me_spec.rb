require "rails_helper"

RSpec.describe "/api/v1/me" do
  let(:user) { create(:user, display_name: "Sam") }

  it "returns the current user" do
    get "/api/v1/me", headers: auth_headers(user)
    expect(json["user"]).to include("id" => user.id, "display_name" => "Sam", "currency_symbol" => "€")
  end

  it "updates display name and currency symbol but never the role" do
    patch "/api/v1/me", params: { display_name: "Sammy", currency_symbol: "$", role: "owner" },
                        headers: auth_headers(user), as: :json

    expect(response).to have_http_status(:ok)
    expect(json["user"]).to include("display_name" => "Sammy", "currency_symbol" => "$")
    expect(user.reload).to be_member
  end

  it "rejects unknown currency symbols" do
    patch "/api/v1/me", params: { currency_symbol: "BTC" }, headers: auth_headers(user), as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end
end
