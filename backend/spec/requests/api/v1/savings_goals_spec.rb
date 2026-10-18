require "rails_helper"

RSpec.describe "/api/v1/savings/goals" do
  let(:household) { create(:household, savings_balance: 1000) }
  let(:headers) { auth_headers(create(:user, household: household)) }

  it "creates a goal, setting money aside, and returns the whole fund" do
    post "/api/v1/savings/goals", params: { name: " BMW 1300 GSA ", amount: "600", target_amount: "6000" },
                                  headers: headers, as: :json

    expect(response).to have_http_status(:created)
    expect(json).to include("balance" => "1000.00", "set_aside" => "600.00", "free" => "400.00")
    expect(json["goals"].sole).to include("name" => "BMW 1300 GSA", "amount" => "600.00", "target_amount" => "6000.00",
                                          "remaining" => "5400.00")
  end

  it "creates a goal with nothing set aside and no target" do
    post "/api/v1/savings/goals", params: { name: "E-drums", amount: "" }, headers: headers, as: :json

    expect(json["goals"].sole).to include("amount" => "0.00", "target_amount" => nil, "remaining" => nil)
    expect(json["free"]).to eq("1000.00")
  end

  it "refuses to set aside more than is free, and invalid goals" do
    create(:savings_goal, household: household, amount: "800.00")

    post "/api/v1/savings/goals", params: { name: "Phone", amount: "300" }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json["error"]).to include("code" => "insufficient_funds",
                                     "message" => "Your free savings are 200.00: you can add up to that to Phone")

    post "/api/v1/savings/goals", params: { name: "", target_amount: "-5" }, headers: headers, as: :json
    expect(json.dig("error", "details")).to include("name", "target_amount")
  end

  it "changes a goal: more or less set aside, a new target or name" do
    goal = create(:savings_goal, household: household, name: "BMW", amount: "600.00")

    patch "/api/v1/savings/goals/#{goal.id}", params: { amount: "1000", target_amount: "" }, headers: headers, as: :json
    expect(json).to include("free" => "0.00")

    patch "/api/v1/savings/goals/#{goal.id}", params: { name: "Moto", amount: "250" }, headers: headers, as: :json
    expect(json["goals"].sole).to include("name" => "Moto", "amount" => "250.00")
    expect(json["free"]).to eq("750.00")
  end

  it "moves money between free savings and a goal" do
    goal = create(:savings_goal, household: household, name: "BMW", amount: "200.00")

    post "/api/v1/savings/goals/#{goal.id}/move", params: { direction: "add", amount: "300" }, headers: headers, as: :json
    expect(json).to include("balance" => "1000.00", "set_aside" => "500.00", "free" => "500.00")

    post "/api/v1/savings/goals/#{goal.id}/move", params: { direction: "remove", amount: "124" }, headers: headers, as: :json
    expect(json["goals"].sole).to include("amount" => "376.00")
    expect(json["free"]).to eq("624.00")
  end

  it "explains bad moves" do
    goal = create(:savings_goal, household: household, name: "BMW", amount: "200.00")
    move = ->(params) { post "/api/v1/savings/goals/#{goal.id}/move", params: params, headers: headers, as: :json }

    move.call(direction: "sideways", amount: "1")
    expect(json.dig("error", "code")).to eq("invalid_direction")
    move.call(direction: "add", amount: "abc")
    expect(json.dig("error", "code")).to eq("invalid_amount")
    move.call(direction: "add", amount: "-5")
    expect(json.dig("error", "code")).to eq("invalid_amount")
    move.call(direction: "remove", amount: "201")
    expect(json["error"]).to include("code" => "insufficient_funds", "message" => "BMW has 200.00: you can take out up to that")
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "archives a goal, releasing its money" do
    goal = create(:savings_goal, household: household, amount: "600.00")

    delete "/api/v1/savings/goals/#{goal.id}", headers: headers

    expect(json).to include("goals" => [], "free" => "1000.00")
    expect(goal.reload).to be_archived
  end

  it "only touches the household's active goals" do
    other = create(:savings_goal)
    archived = create(:savings_goal, household: household).tap(&:archive!)

    patch "/api/v1/savings/goals/#{other.id}", params: { amount: "1" }, headers: headers, as: :json
    expect(response).to have_http_status(:not_found)
    delete "/api/v1/savings/goals/#{archived.id}", headers: headers
    expect(response).to have_http_status(:not_found)
  end
end
