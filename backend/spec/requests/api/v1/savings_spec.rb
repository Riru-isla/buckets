require "rails_helper"

RSpec.describe "/api/v1/savings" do
  let(:household) { create(:household) }
  let(:user) { create(:user, household: household, display_name: "Alex") }
  let(:headers) { auth_headers(user) }

  def move(params)
    post "/api/v1/savings/movements", params: params, headers: headers, as: :json
  end

  describe "GET /" do
    it "returns the balance and the history, newest first" do
      bucket = create(:bucket, household: household, name: "Day to day", color: "violet")
      SavingsMovement.record!(household: household, amount: "300", kind: :month_leftover, bucket: bucket,
                              description: "Leftover from Day to day, October 2026", occurred_on: Date.new(2026, 10, 31))
      SavingsMovement.record!(household: household, amount: "-50", kind: :withdrawal, description: "Concert",
                              occurred_on: Date.new(2026, 11, 3), created_by: user)
      SavingsMovement.record!(household: create(:household), amount: "999", kind: :deposit, description: "Not mine")

      get "/api/v1/savings", headers: headers

      expect(json["balance"]).to eq("250.00")
      expect(json["movements"].map { it["description"] }).to eq([ "Concert", "Leftover from Day to day, October 2026" ])
      expect(json["movements"].first).to include("kind" => "withdrawal", "amount" => "-50.00", "balance_after" => "250.00",
                                                 "occurred_on" => "2026-11-03", "created_by" => "Alex", "bucket_color" => nil)
      expect(json["movements"].last).to include("bucket_id" => bucket.id, "bucket_color" => "violet")
    end

    it "starts empty" do
      get "/api/v1/savings", headers: headers
      expect(json).to eq("balance" => "0.00", "set_aside" => "0.00", "free" => "0.00", "goals" => [], "movements" => [])
    end
  end

  describe "POST /movements" do
    it "adds money" do
      travel_to Date.new(2026, 11, 5) do
        move(kind: "deposit", amount: "200.00", description: "Birthday money")
      end

      expect(response).to have_http_status(:created)
      expect(json["balance"]).to eq("200.00")
      expect(json["movements"].sole).to include("kind" => "deposit", "amount" => "200.00", "occurred_on" => "2026-11-05",
                                                "description" => "Birthday money", "created_by" => "Alex")
    end

    it "takes money out, with an optional date and a default description" do
      household.update!(savings_balance: 500)
      move(kind: "withdrawal", amount: "120", occurred_on: "2026-11-02")

      expect(json["balance"]).to eq("380.00")
      expect(json["movements"].sole).to include("amount" => "-120.00", "description" => "Withdrawal",
                                                "occurred_on" => "2026-11-02")
    end

    it "takes money out of a goal or adds to one, showing the goal in the history" do
      goal = create(:savings_goal, household: household, name: "BMW", amount: "0.00")
      move(kind: "deposit", amount: "500", savings_goal_id: goal.id)
      move(kind: "withdrawal", amount: "120", savings_goal_id: goal.id, description: "Helmet")

      expect(json).to include("balance" => "380.00", "set_aside" => "380.00", "free" => "0.00")
      expect(json["movements"].first).to include("savings_goal_id" => goal.id, "savings_goal_name" => "BMW")
    end

    it "refuses to take out more than there is" do
      household.update!(savings_balance: 50)
      move(kind: "withdrawal", amount: "60")
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to include("code" => "insufficient_funds")
      expect(household.reload.savings_balance).to eq(50)
    end

    it "only accepts deposits and withdrawals" do
      move(kind: "month_leftover", amount: "10")
      expect(json.dig("error", "code")).to eq("invalid_kind")
    end

    it "requires a positive amount" do
      [ "0", "-5", "abc", nil ].each do |amount|
        move(kind: "deposit", amount: amount)
        expect(json.dig("error", "code")).to eq("invalid_amount")
      end
    end

    it "requires a kind" do
      move(amount: "10")
      expect(json.dig("error", "code")).to eq("parameter_missing")
    end

    it "validates the description" do
      move(kind: "deposit", amount: "10", description: "x" * 101)
      expect(json.dig("error", "code")).to eq("validation_failed")
    end

    it "requires authentication" do
      post "/api/v1/savings/movements", params: { kind: "deposit", amount: "10" }, as: :json
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
