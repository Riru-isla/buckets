require "rails_helper"

RSpec.describe Category do
  let(:household) { create(:household) }

  it { is_expected.to belong_to(:household) }
  it { is_expected.to have_many(:expenses).dependent(:restrict_with_error) }

  it "creates the default set for a household in order" do
    expect(household.categories.ordered.pluck(:name)).to eq(described_class::DEFAULTS)
  end

  it "is unique by name among active categories" do
    expect(build(:category, household: household, name: "groceries")).not_to be_valid
  end

  it "can be archived and its name reused" do
    household.categories.find_by!(name: "Hobbies").archive!
    expect(household.categories.active.pluck(:name)).not_to include("Hobbies")
    expect(build(:category, household: household, name: "Hobbies")).to be_valid
  end
end
