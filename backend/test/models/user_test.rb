require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "email is normalized and unique case-insensitively" do
    user = User.new(household: households(:smith), email: "  ALEX@Example.TEST ", password: "password123", display_name: "Dup")

    assert_equal "alex@example.test", user.email
    assert_not user.valid?
    assert_includes user.errors[:email], "has already been taken"
  end

  test "currency symbol defaults to euro and only accepts known symbols" do
    user = User.new(household: households(:smith), email: "new@example.test", password: "password123", display_name: "New")

    assert_equal "€", user.currency_symbol
    user.currency_symbol = "BTC"
    assert_not user.valid?
  end

  test "password must be at least 8 characters" do
    user = User.new(household: households(:smith), email: "new@example.test", password: "short", display_name: "New")

    assert_not user.valid?
    assert user.errors[:password].any?
  end
end
