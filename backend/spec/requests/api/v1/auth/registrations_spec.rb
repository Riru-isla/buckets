require "rails_helper"

RSpec.describe "POST /api/v1/auth/register" do
  let(:base) { { email: "new@example.test", password: "password123", display_name: "Riley" } }

  it "creates a household with the user as owner and returns tokens" do
    expect { post "/api/v1/auth/register", params: base.merge(household_name: "Home"), as: :json }
      .to change(User, :count).by(1).and change(Household, :count).by(1)

    expect(response).to have_http_status(:created)
    expect(json["user"]).to include("role" => "owner", "email" => "new@example.test")
    expect(Household.find(json["user"]["household_id"]).name).to eq("Home")
    expect(json).to include("access_token", "refresh_token", "token_type" => "Bearer", "expires_in" => 900)
  end

  it "defaults the household name from the display name" do
    post "/api/v1/auth/register", params: base, as: :json
    expect(Household.last.name).to eq("Riley's household")
  end

  it "opens the current month for the new household" do
    post "/api/v1/auth/register", params: base, as: :json
    expect(Household.last.current_month).to be_present
  end

  it "joins an existing household via invite code (case/space-insensitive)" do
    household = create(:household, invite_code: "SMTH2345")

    expect { post "/api/v1/auth/register", params: base.merge(invite_code: " smth2345 "), as: :json }
      .not_to change(Household, :count)

    expect(response).to have_http_status(:created)
    expect(json["user"]).to include("role" => "member", "household_id" => household.id)
  end

  it "can be closed to new households, still letting people join with an invite code" do
    stub_const("ENV", ENV.to_h.merge("ALLOW_NEW_HOUSEHOLDS" => "false"))
    household = create(:household, invite_code: "SMTH2345")

    expect { post "/api/v1/auth/register", params: base, as: :json }.not_to change(Household, :count)
    expect(response).to have_http_status(:forbidden)
    expect(json.dig("error", "code")).to eq("registration_closed")

    post "/api/v1/auth/register", params: base.merge(invite_code: "SMTH2345"), as: :json
    expect(json["user"]).to include("household_id" => household.id)
  end

  it "rejects unknown invite codes and creates nothing" do
    expect { post "/api/v1/auth/register", params: base.merge(invite_code: "NOPE0000"), as: :json }
      .not_to change { [ User.count, Household.count ] }

    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig("error", "code")).to eq("invalid_invite_code")
  end

  it "rolls back the new household when the user is invalid" do
    expect { post "/api/v1/auth/register", params: { email: "bad", password: "short", display_name: "" }, as: :json }
      .not_to change { [ User.count, Household.count, Month.count ] }

    expect(response).to have_http_status(:unprocessable_content)
    expect(json["error"]).to include("code" => "validation_failed")
    expect(json.dig("error", "details")).to include("email", "password", "display_name")
  end

  it "cannot be used to make yourself owner of an existing household" do
    create(:household, invite_code: "SMTH2345")
    post "/api/v1/auth/register", params: base.merge(invite_code: "SMTH2345", role: "owner"), as: :json
    expect(json.dig("user", "role")).to eq("member")
  end
end
