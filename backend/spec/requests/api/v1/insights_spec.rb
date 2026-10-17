require "rails_helper"

RSpec.describe "GET /api/v1/insights" do
  let(:household) { create(:household) }
  let(:headers) { auth_headers(create(:user, household: household)) }

  it "reports on the open month by default" do
    create(:expense, household: household, amount: "42.00")
    get "/api/v1/insights", headers: headers

    expect(response).to have_http_status(:ok)
    expect(json.dig("insights", "month")).to include("id" => household.current_month.id, "so_far" => true)
    expect(json.dig("insights", "totals", "spent")).to eq("42.00")
  end

  it "reports on a chosen month of the household" do
    october = household.current_month
    Months::Close.call(october, today: october.starts_on.next_month)

    get "/api/v1/insights", params: { month_id: october.id }, headers: headers

    expect(json.dig("insights", "month")).to include("id" => october.id, "status" => "closed", "so_far" => false)
  end

  it "returns 404 for another household's month" do
    get "/api/v1/insights", params: { month_id: create(:household).current_month.id }, headers: headers
    expect(response).to have_http_status(:not_found)
  end
end
