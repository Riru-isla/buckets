require "rails_helper"

RSpec.describe "/api/v1/household" do
  let(:household) { create(:household, invite_code: "SMTH2345") }
  let(:owner) { create(:user, :owner, household: household, display_name: "Alex") }
  let(:member) { create(:user, household: household, display_name: "Sam") }

  describe "GET" do
    it "shows members their household without the invite code" do
      owner
      get "/api/v1/household", headers: auth_headers(member)

      expect(json.dig("household", "id")).to eq(household.id)
      expect(json.dig("household", "invite_code")).to be_nil
      expect(json.dig("household", "members").map { it["display_name"] }).to eq(%w[Alex Sam])
    end

    it "shows the owner the invite code" do
      get "/api/v1/household", headers: auth_headers(owner)
      expect(json.dig("household", "invite_code")).to eq("SMTH2345")
    end

    it "only ever shows the user's own household" do
      outsider = create(:user, :owner)
      get "/api/v1/household", headers: auth_headers(outsider)
      expect(json.dig("household", "id")).to eq(outsider.household_id)
    end
  end

  describe "PATCH" do
    it "lets the owner rename the household" do
      patch "/api/v1/household", params: { name: "Renamed" }, headers: auth_headers(owner), as: :json
      expect(response).to have_http_status(:ok)
      expect(household.reload.name).to eq("Renamed")
    end

    it "forbids members" do
      patch "/api/v1/household", params: { name: "Renamed" }, headers: auth_headers(member), as: :json
      expect(response).to have_http_status(:forbidden)
      expect(json.dig("error", "code")).to eq("forbidden")
    end

    it "validates the name" do
      patch "/api/v1/household", params: { name: "" }, headers: auth_headers(owner), as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "POST /invite_code" do
    it "lets the owner regenerate it" do
      post "/api/v1/household/invite_code", headers: auth_headers(owner)
      expect(json.dig("household", "invite_code")).not_to eq("SMTH2345")
    end

    it "forbids members" do
      post "/api/v1/household/invite_code", headers: auth_headers(member)
      expect(response).to have_http_status(:forbidden)
    end
  end
end
