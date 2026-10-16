require "rails_helper"

RSpec.describe Tag do
  subject { build(:tag) }

  it { is_expected.to belong_to(:household) }
  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_length_of(:name).is_at_most(30) }

  it "normalizes names to lowercase without # or extra spaces" do
    expect(build(:tag, name: "  #Warhammer  40k ").name).to eq("warhammer 40k")
  end

  it "is unique per household" do
    existing = create(:tag, name: "gift")
    expect(build(:tag, household: existing.household, name: "GIFT")).not_to be_valid
    expect(build(:tag, name: "gift")).to be_valid
  end

  describe ".normalize_list" do
    it "accepts a comma-separated string or an array, dropping blanks and duplicates" do
      expect(described_class.normalize_list("Warhammer, #gift ,warhammer,,")).to eq(%w[warhammer gift])
      expect(described_class.normalize_list([ "A", " a ", nil ])).to eq(%w[a])
      expect(described_class.normalize_list(nil)).to eq([])
    end
  end
end
