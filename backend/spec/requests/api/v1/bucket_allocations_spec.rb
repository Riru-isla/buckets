require "rails_helper"

RSpec.describe "PATCH /api/v1/months/:month_id/allocations/:id" do
  let(:household) { create(:household) }
  let(:user) { create(:user, household: household) }
  let!(:bucket) { create(:bucket, household: household, monthly_amount: "1000.00") }
  let(:month) { household.current_month }
  let(:allocation) { month.bucket_allocations.find_by!(bucket: bucket) }

  it "adjusts this month only and returns the updated month totals" do
    patch "/api/v1/months/#{month.id}/allocations/#{allocation.id}", params: { amount: "800.00" },
                                                                     headers: auth_headers(user), as: :json

    expect(response).to have_http_status(:ok)
    expect(json["allocation"]).to include("amount" => "800.00", "bucket_name" => bucket.name,
                                          "spent" => "0.00", "remaining" => "800.00")
    expect(json.dig("month", "total_allocated")).to eq("800.00")
    expect(bucket.reload.monthly_amount).to eq(1000)
  end

  it "requires an amount" do
    patch "/api/v1/months/#{month.id}/allocations/#{allocation.id}", params: {}, headers: auth_headers(user), as: :json
    expect(response).to have_http_status(:bad_request)
    expect(json.dig("error", "code")).to eq("parameter_missing")
  end

  it "rejects invalid amounts" do
    patch "/api/v1/months/#{month.id}/allocations/#{allocation.id}", params: { amount: "-1" },
                                                                     headers: auth_headers(user), as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "rejects changes to a closed month" do
    month.update!(status: :closed)
    patch "/api/v1/months/#{month.id}/allocations/#{allocation.id}", params: { amount: "1.00" },
                                                                     headers: auth_headers(user), as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig("error", "details")).to include("month")
  end

  it "returns 404 for another household's allocation" do
    foreign = create(:bucket).current_allocation
    patch "/api/v1/months/#{foreign.month_id}/allocations/#{foreign.id}", params: { amount: "1.00" },
                                                                          headers: auth_headers(user), as: :json
    expect(response).to have_http_status(:not_found)
  end

  it "returns 404 when the allocation is not in the given month" do
    other_month = create(:month, household: household, starts_on: month.starts_on.prev_month)
    patch "/api/v1/months/#{other_month.id}/allocations/#{allocation.id}", params: { amount: "1.00" },
                                                                           headers: auth_headers(user), as: :json
    expect(response).to have_http_status(:not_found)
  end
end
