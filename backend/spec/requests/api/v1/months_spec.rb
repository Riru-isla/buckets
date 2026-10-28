require "rails_helper"

RSpec.describe "/api/v1/months" do
  let(:household) { travel_to(Date.new(2026, 10, 5)) { create(:household) } }
  let(:user) { create(:user, household: household) }
  let(:october) { household.current_month }

  before do
    create(:bucket, household: household, name: "Savings", kind: :savings, monthly_amount: "1000.00")
    create(:bucket, household: household, name: "Day to day", monthly_amount: "1000.00")
    create(:income_source, household: household, name: "Job", expected_amount: "2400.00")
  end

  describe "GET /current" do
    it "returns the open month with its allocations in bucket order" do
      travel_to Date.new(2026, 10, 14) do
        get "/api/v1/months/current", headers: auth_headers(user)
      end

      expect(json["month"]).to include(
        "id" => october.id, "year" => 2026, "month" => 10, "starts_on" => "2026-10-01",
        "ends_on" => "2026-10-31", "status" => "open", "needs_closing" => false, "total_allocated" => "2000.00",
        "expected_income" => "2400.00", "real_income" => "0.00", "unallocated" => "400.00"
      )
      expect(json["month"]).to include("total_spent" => "0.00", "total_expected_expenses" => "0.00",
                                       "left_to_spend" => "2000.00")
      expect(json.dig("month", "income_entries").sole).to include("income_source_name" => "Job", "real_amount" => nil)
      expect(json.dig("month", "allocations").map { it["bucket_name"] }).to eq([ "Savings", "Day to day" ])
      expect(json.dig("month", "allocations").first).to include("kind" => "savings", "amount" => "1000.00",
                                                                  "bucket_color" => "teal")
    end

    it "flags the month for closing once the calendar moves on" do
      travel_to Date.new(2026, 11, 2) do
        get "/api/v1/months/current", headers: auth_headers(user)
      end
      expect(json.dig("month", "needs_closing")).to be(true)
    end
  end

describe "bucket figures" do
  it "shows spent, expected, remaining and free per bucket" do
    day_to_day = household.buckets.find_by!(name: "Day to day")
    create(:expense, household: household, bucket: day_to_day, amount: "300.00")
    create(:expense, :expected, household: household, bucket: day_to_day, amount: "800.00")

    get "/api/v1/months/current", headers: auth_headers(user)

    allocation = json.dig("month", "allocations").find { it["bucket_name"] == "Day to day" }
    expect(allocation).to include("amount" => "1000.00", "spent" => "300.00", "expected" => "800.00",
                                  "remaining" => "700.00", "free" => "-100.00")
    savings = json.dig("month", "allocations").find { it["bucket_name"] == "Savings" }
    expect(savings).to include("spent" => "0.00", "expected" => "0.00", "free" => "1000.00")
    expect(json["month"]).to include("total_spent" => "300.00", "total_expected_expenses" => "800.00",
                                     "left_to_spend" => "1700.00")
  end
end

describe "GET /" do
    it "lists the household's months newest first, without allocations" do
      create(:month, household: household, starts_on: Date.new(2026, 9, 1))
      create(:month, household: create(:household), starts_on: Date.new(2026, 8, 1))

      get "/api/v1/months", headers: auth_headers(user)

      expect(json["months"].map { it["starts_on"] }).to eq(%w[2026-10-01 2026-09-01])
      expect(json["months"].first).not_to have_key("allocations")
      expect(json["months"].first).not_to have_key("income_entries")
    end
  end

  describe "GET /:id" do
    it "shows a month of the household" do
      get "/api/v1/months/#{october.id}", headers: auth_headers(user)
      expect(json.dig("month", "id")).to eq(october.id)
    end

    it "returns 404 for another household's month" do
      get "/api/v1/months/#{create(:household).current_month.id}", headers: auth_headers(user)
      expect(response).to have_http_status(:not_found)
      expect(json.dig("error", "code")).to eq("not_found")
    end
  end

  describe "POST /:id/close_preview" do
    it "shows the next month with the decisions and plan applied, without saving anything" do
      day_to_day = household.buckets.find_by!(name: "Day to day")
      create(:expense, household: household, bucket: day_to_day, amount: "600.00")

      travel_to Date.new(2026, 11, 1) do
        post "/api/v1/months/#{october.id}/close_preview", params: {
          buckets: [ { bucket_id: day_to_day.id, action: "to_savings" } ],
          plan: { new_incomes: [ { name: "Freelance", expected_amount: "300.00" } ] }
        }, headers: auth_headers(user), as: :json
      end

      expect(response).to have_http_status(:ok)
      expect(json["month"]).to include("starts_on" => "2026-11-01", "expected_income" => "2700.00",
                                       "total_allocated" => "2000.00")
      expect(json["savings_balance"]).to eq("400.00")

      expect(october.reload).to be_open
      expect(household.months.count).to eq(1)
      expect(household.income_sources.pluck(:name)).to eq(%w[Job])
      expect(household.reload.savings_balance).to eq(0)
    end

    it "reports invalid input like closing does" do
      post "/api/v1/months/#{october.id}/close_preview",
           params: { plan: { buckets: [ { bucket_id: 0, amount: "1" } ] } }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "code")).to eq("invalid_close")
    end

    it "reports validation errors in the plan" do
      post "/api/v1/months/#{october.id}/close_preview",
           params: { plan: { new_incomes: [ { name: "", expected_amount: "1" } ] } }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "code")).to eq("validation_failed")
    end

    it "refuses for a closed month" do
      closed = create(:month, household: household, starts_on: Date.new(2026, 9, 1))
      post "/api/v1/months/#{closed.id}/close_preview", headers: auth_headers(user), as: :json
      expect(json.dig("error", "code")).to eq("month_not_open")
    end
  end

  describe "POST /:id/close" do
    it "closes the month and returns the new open month" do
      travel_to Date.new(2026, 11, 1) do
        post "/api/v1/months/#{october.id}/close", headers: auth_headers(user)
      end

      expect(response).to have_http_status(:ok)
      expect(json["month"]).to include("starts_on" => "2026-11-01", "opened_on" => "2026-11-01", "status" => "open",
                                       "total_allocated" => "2000.00")
      expect(october.reload).to be_closed
    end

    it "starts the new month on the day its paycheck arrived" do
      travel_to Date.new(2026, 10, 29) do
        post "/api/v1/months/#{october.id}/close", params: { paid_on: "2026-10-28" }, headers: auth_headers(user), as: :json
      end

      expect(json["month"]).to include("starts_on" => "2026-11-01", "opened_on" => "2026-10-28")
    end

    it "applies leftover decisions and moves chosen expected expenses" do
      day_to_day = household.buckets.find_by!(name: "Day to day")
      savings = household.buckets.find_by!(name: "Savings")
      create(:expense, household: household, bucket: day_to_day, amount: "600.00")
      car = create(:expense, :expected, household: household, bucket: day_to_day, description: "Car repair")

      travel_to Date.new(2026, 11, 1) do
        post "/api/v1/months/#{october.id}/close", params: {
          buckets: [ { bucket_id: day_to_day.id, action: "to_savings" },
                     { bucket_id: savings.id, action: "carry_over" } ],
          move_expected_expense_ids: [ car.id ]
        }, headers: auth_headers(user), as: :json
      end

      expect(json["savings_balance"]).to eq("400.00")
      allocations = json.dig("month", "allocations").index_by { it["bucket_name"] }
      expect(allocations["Savings"]).to include("amount" => "2000.00", "carried_over" => "1000.00",
                                                "leftover_amount" => nil, "leftover_action" => nil)
      expect(allocations["Day to day"]).to include("amount" => "1000.00", "carried_over" => "0.00",
                                                   "expected" => "25.00")
      expect(car.reload.month.starts_on).to eq(Date.new(2026, 11, 1))

      get "/api/v1/months/#{october.id}", headers: auth_headers(user)
      closed = json.dig("month", "allocations").index_by { it["bucket_name"] }
      expect(closed["Day to day"]).to include("leftover_amount" => "400.00", "leftover_action" => "to_savings")
    end

    it "applies the plan for the new month" do
      day_to_day = household.buckets.find_by!(name: "Day to day")
      job = household.income_sources.find_by!(name: "Job")

      travel_to Date.new(2026, 11, 1) do
        post "/api/v1/months/#{october.id}/close", params: {
          plan: { buckets: [ { bucket_id: day_to_day.id, amount: "900.00" } ],
                  incomes: [ { income_source_id: job.id, expected_amount: "2500.00" } ],
                  new_incomes: [ { name: "Freelance", expected_amount: "300.00" } ] }
        }, headers: auth_headers(user), as: :json
      end

      expect(json["month"]).to include("expected_income" => "2800.00", "total_allocated" => "1900.00")
      expect(json.dig("month", "income_entries").map { it["income_source_name"] }).to eq(%w[Job Freelance])
    end

    it "rejects invalid leftover decisions without closing" do
      post "/api/v1/months/#{october.id}/close",
           params: { buckets: [ { bucket_id: household.buckets.first.id, action: "spend_it" } ] },
           headers: auth_headers(user), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to include("code" => "invalid_close", "message" => 'Unknown leftover action "spend_it"')
      expect(october.reload).to be_open
    end

    it "refuses to close an already closed month" do
      closed = create(:month, household: household, starts_on: Date.new(2026, 9, 1))
      post "/api/v1/months/#{closed.id}/close", headers: auth_headers(user)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "code")).to eq("month_not_open")
    end

    it "cannot close another household's month" do
      other_month = create(:household).current_month
      post "/api/v1/months/#{other_month.id}/close", headers: auth_headers(user)
      expect(response).to have_http_status(:not_found)
      expect(other_month.reload).to be_open
    end
  end
end
