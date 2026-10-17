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

  describe "managing tags" do
    let(:household) { create(:household) }
    let(:bucket) { create(:bucket, household: household) }
    let!(:paints) { create(:expense, household: household, bucket: bucket, tag_names: %w[warhamer]) }
    let!(:models) { create(:expense, household: household, bucket: bucket, tag_names: %w[warhamer warhammer]) }
    let!(:recurring) { create(:recurring_expense, household: household, bucket: bucket, tag_names: %w[warhamer tv]) }
    let(:typo) { household.tags.find_by!(name: "warhamer") }

    describe "#rename!" do
      it "renames the tag on expenses and repeating expenses" do
        renamed = typo.rename!("  #Miniatures ")

        expect(renamed).to eq(typo)
        expect(renamed.name).to eq("miniatures")
        expect(paints.reload.tag_names).to eq(%w[miniatures])
        expect(recurring.reload.tag_names).to eq(%w[miniatures tv])
      end

      it "merges into an existing tag with that name, without duplicates" do
        kept = typo.rename!("Warhammer")

        expect(kept.name).to eq("warhammer")
        expect(Tag.exists?(typo.id)).to be(false)
        expect(paints.reload.tag_names).to eq(%w[warhammer])
        expect(models.reload.tag_names).to eq(%w[warhammer])
        expect(recurring.reload.tag_names).to eq(%w[warhammer tv])
        expect(kept.expense_tags.count).to eq(2)
      end

      it "rejects invalid names, changing nothing" do
        expect { typo.rename!("") }.to raise_error(ActiveRecord::RecordInvalid)
        expect(typo.reload.name).to eq("warhamer")
        expect(recurring.reload.tag_names).to eq(%w[warhamer tv])
      end

      it "works in closed months too" do
        paints.month.update!(status: :closed)
        typo.rename!("miniatures")
        expect(paints.reload.tag_names).to eq(%w[miniatures])
      end
    end

    describe "#remove_everywhere!" do
      it "removes the tag from expenses and repeating expenses, keeping them" do
        typo.remove_everywhere!

        expect(Tag.exists?(typo.id)).to be(false)
        expect(paints.reload.tag_names).to eq([])
        expect(models.reload.tag_names).to eq(%w[warhammer])
        expect(recurring.reload.tag_names).to eq(%w[tv])
      end
    end
  end
end
