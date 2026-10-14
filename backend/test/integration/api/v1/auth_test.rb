require "test_helper"

class Api::V1::AuthTest < ActionDispatch::IntegrationTest
  test "register without invite code creates a household with the user as owner" do
    assert_difference [ "User.count", "Household.count" ], 1 do
      post api_v1_register_path, params: { email: "new@example.test", password: "password123",
                                           display_name: "Riley", household_name: "Home" }, as: :json
    end

    assert_response :created
    assert_equal "owner", json["user"]["role"]
    assert_equal "Home", Household.find(json["user"]["household_id"]).name
    assert json["access_token"].present?
    assert json["refresh_token"].present?
  end

  test "second user joins an existing household via invite code (case-insensitive)" do
    assert_no_difference "Household.count" do
      post api_v1_register_path, params: { email: "partner@example.test", password: "password123",
                                           display_name: "Partner", invite_code: " smth2345 " }, as: :json
    end

    assert_response :created
    assert_equal "member", json["user"]["role"]
    assert_equal households(:smith).id, json["user"]["household_id"]
  end

  test "register with an unknown invite code fails and creates nothing" do
    assert_no_difference [ "User.count", "Household.count" ] do
      post api_v1_register_path, params: { email: "x@example.test", password: "password123",
                                           display_name: "X", invite_code: "NOPE0000" }, as: :json
    end

    assert_response :unprocessable_content
    assert_equal "invalid_invite_code", json["error"]["code"]
  end

  test "register with invalid user data rolls back the new household" do
    assert_no_difference [ "User.count", "Household.count" ] do
      post api_v1_register_path, params: { email: "bad", password: "short", display_name: "" }, as: :json
    end

    assert_response :unprocessable_content
    assert_equal "validation_failed", json["error"]["code"]
    assert json["error"]["details"].key?("email")
  end

  test "login returns tokens and the access token works on protected endpoints" do
    post api_v1_login_path, params: { email: "ALEX@example.test", password: "password123" }, as: :json
    assert_response :success

    get api_v1_me_path, headers: { "Authorization" => "Bearer #{json['access_token']}" }
    assert_response :success
    assert_equal "alex@example.test", json["user"]["email"]
  end

  test "login with wrong password is rejected" do
    post api_v1_login_path, params: { email: "alex@example.test", password: "wrong-password" }, as: :json

    assert_response :unauthorized
    assert_equal "invalid_credentials", json["error"]["code"]
  end

  test "protected endpoints reject missing, malformed and expired tokens" do
    get api_v1_me_path
    assert_response :unauthorized

    get api_v1_me_path, headers: { "Authorization" => "Bearer not-a-jwt" }
    assert_response :unauthorized

    expired = Auth::AccessToken.encode(users(:owner), now: 1.hour.ago)
    get api_v1_me_path, headers: { "Authorization" => "Bearer #{expired}" }
    assert_response :unauthorized
  end

  test "refresh rotates the refresh token; the old one cannot be reused" do
    _record, raw = RefreshToken.issue_for(users(:owner))

    post api_v1_refresh_path, params: { refresh_token: raw }, as: :json
    assert_response :success
    new_refresh = json["refresh_token"]
    assert_not_equal raw, new_refresh

    post api_v1_refresh_path, params: { refresh_token: raw }, as: :json
    assert_response :unauthorized

    post api_v1_refresh_path, params: { refresh_token: new_refresh }, as: :json
    assert_response :success
  end

  test "logout revokes the refresh token" do
    _record, raw = RefreshToken.issue_for(users(:owner))

    delete api_v1_logout_path, params: { refresh_token: raw }, headers: auth_headers(users(:owner)), as: :json
    assert_response :no_content

    post api_v1_refresh_path, params: { refresh_token: raw }, as: :json
    assert_response :unauthorized
  end

  test "logout cannot revoke another user's refresh token" do
    _record, raw = RefreshToken.issue_for(users(:outsider))

    delete api_v1_logout_path, params: { refresh_token: raw }, headers: auth_headers(users(:owner)), as: :json

    assert RefreshToken.find_active(raw)
  end
end
