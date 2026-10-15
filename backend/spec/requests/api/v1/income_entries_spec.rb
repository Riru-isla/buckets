require "rails_helper"

RSpec.describe "PATCH /api/v1/months/:month_id/income_entries/:id" do
  let(:household) { create(:household) }
  let(:user) { create(:user, household: household) }
  let!(:source) { create(:income_source, household: household, name: "Job", expected_amount: "2000.00") }
  let(:month) { household.current_month }
  let(:entry) { month.income_entries.find_by!(income_source: source) }
  let(:path) { "/api/v1/months/#{month.id}/income_entries/#{entry.id}" }

  it "records the real amount and returns the difference and month totals" do
    patch path, params: { real_amount: "1850.50" }, headers: auth_headers(user), as: :json

    expect(response).to have_http_status(:ok)
    expect(json["income_entry"]).to include(
      "income_source_name" => "Job", "expected_amount" => "2000.00",
      "real_amount" => "1850.50", "difference" => "-149.50"
    )
    expect(json["month"]).to include("expected_income" => "2000.00", "real_income" => "1850.50")
  end

  it "clears the real amount with null" do
    entry.update!(real_amount: "2000.00")
    patch path, params: { real_amount: nil }, headers: auth_headers(user), as: :json
    expect(json["income_entry"]).to include("real_amount" => nil, "difference" => nil)
  end

  it "adjusts this month's expected amount without touching the source" do
    patch path, params: { expected_amount: "1500.00" }, headers: auth_headers(user), as: :json
    expect(json.dig("income_entry", "expected_amount")).to eq("1500.00")
    expect(source.reload.expected_amount).to eq(2000)
  end

  it "rejects invalid amounts" do
    patch path, params: { real_amount: "-5" }, headers: auth_headers(user), as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig("error", "details")).to include("real_amount")
  end

  it "rejects changes to a closed month" do
    entry
    month.update!(status: :closed)
    patch path, params: { real_amount: "1.00" }, headers: auth_headers(user), as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "returns 404 for another household's entry" do
    other = create(:income_source)
    foreign = other.current_entry
    patch "/api/v1/months/#{foreign.month_id}/income_entries/#{foreign.id}", params: { real_amount: "1" },
                                                                             headers: auth_headers(user), as: :json
    expect(response).to have_http_status(:not_found)
    expect(foreign.reload.real_amount).to be_nil
  end
end
