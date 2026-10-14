require "test_helper"

class Api::V1::HouseholdsTest < ActionDispatch::IntegrationTest
  test "members see their own household and its members, but not the invite code" do
    get api_v1_household_path, headers: auth_headers(users(:member))

    assert_response :success
    assert_equal households(:smith).id, json["household"]["id"]
    assert_nil json["household"]["invite_code"]
    assert_equal %w[Alex Sam], json["household"]["members"].map { _1["display_name"] }.sort
  end

  test "owner sees the invite code" do
    get api_v1_household_path, headers: auth_headers(users(:owner))

    assert_equal "SMTH2345", json["household"]["invite_code"]
  end

  test "a user only ever sees their own household" do
    get api_v1_household_path, headers: auth_headers(users(:outsider))

    assert_equal households(:other).id, json["household"]["id"]
    assert_not_includes json["household"]["members"].map { _1["display_name"] }, "Alex"
  end

  test "owner can rename the household, members cannot" do
    patch api_v1_household_path, params: { name: "Renamed" }, headers: auth_headers(users(:member)), as: :json
    assert_response :forbidden

    patch api_v1_household_path, params: { name: "Renamed" }, headers: auth_headers(users(:owner)), as: :json
    assert_response :success
    assert_equal "Renamed", households(:smith).reload.name
  end

  test "owner can regenerate the invite code, members cannot" do
    post invite_code_api_v1_household_path, headers: auth_headers(users(:member))
    assert_response :forbidden

    post invite_code_api_v1_household_path, headers: auth_headers(users(:owner))
    assert_response :success
    assert_not_equal "SMTH2345", json["household"]["invite_code"]
  end

  test "user can update display name and currency symbol, but not role" do
    patch api_v1_me_path, params: { display_name: "Sammy", currency_symbol: "$", role: "owner" },
                          headers: auth_headers(users(:member)), as: :json

    assert_response :success
    assert_equal "Sammy", json["user"]["display_name"]
    assert_equal "$", json["user"]["currency_symbol"]
    assert_equal "member", users(:member).reload.role
  end
end
