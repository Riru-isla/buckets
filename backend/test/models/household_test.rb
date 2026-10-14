require "test_helper"

class HouseholdTest < ActiveSupport::TestCase
  test "generates a readable unique invite code on create" do
    household = Household.create!(name: "New")

    assert_match(/\A[A-HJ-NP-Z2-9]{8}\z/, household.invite_code)
  end

  test "regenerating the invite code replaces the old one" do
    household = households(:smith)
    old_code = household.invite_code

    household.regenerate_invite_code!

    assert_not_equal old_code, household.reload.invite_code
  end
end
