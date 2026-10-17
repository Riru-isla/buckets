require "rails_helper"

RSpec.describe Household do
  subject(:household) { create(:household) }

  it { is_expected.to have_many(:users).dependent(:restrict_with_error) }
  it { is_expected.to have_many(:months).dependent(:destroy) }
  it { is_expected.to have_many(:buckets).dependent(:destroy) }
  it { is_expected.to have_many(:income_sources).dependent(:destroy) }
  it { is_expected.to have_many(:categories).dependent(:destroy) }
  it { is_expected.to have_many(:tags).dependent(:destroy) }
  it { is_expected.to have_many(:expenses).dependent(:delete_all) }
  it { is_expected.to have_many(:savings_movements).dependent(:delete_all) }
  it { is_expected.to have_many(:recurring_expenses).dependent(:destroy) }

  it "can be destroyed with all its data, including closed months with expenses" do
    bucket = create(:bucket, household: household)
    expense = create(:expense, household: household, bucket: bucket, tag_names: %w[a])
    create(:recurring_expense, household: household, bucket: bucket)
    expense.month.update!(status: :closed)

    expect { household.destroy! }.to change(Expense, :count).by(-1).and change(Tag, :count).by(-1)
  end

  it "gets the default categories on creation" do
    expect(household.categories.count).to eq(Category::DEFAULTS.size)
  end
  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_length_of(:name).is_at_most(100) }

  describe "invite code" do
    it "generates a readable 8-character code without ambiguous characters" do
      expect(household.invite_code).to match(/\A[A-HJ-NP-Z2-9]{8}\z/)
    end

    it "retries when a generated code is already taken" do
      create(:household, invite_code: "AAAAAAAA")
      allow(described_class::INVITE_CODE_ALPHABET).to receive(:sample).and_return(*Array.new(8, "A"), *Array.new(8, "B"))

      expect(create(:household).invite_code).to eq("BBBBBBBB")
    end

    it "keeps an explicitly given code" do
      expect(create(:household, invite_code: "ABCD2345").invite_code).to eq("ABCD2345")
    end

    it "is unique" do
      duplicate = build(:household, invite_code: household.invite_code)
      expect(duplicate).not_to be_valid
    end

    it "can be regenerated" do
      expect { household.regenerate_invite_code! }.to change { household.reload.invite_code }
    end

    it "normalizes user input" do
      expect(described_class.normalize_invite_code("  abcd2345 ")).to eq("ABCD2345")
    end
  end

  describe "months" do
    it "opens the current calendar month on creation" do
      travel_to Date.new(2026, 10, 14) do
        expect(household.current_month).to have_attributes(starts_on: Date.new(2026, 10, 1), status: "open")
      end
    end

    it "current_month! opens a month when none is open (e.g. legacy data)" do
      household.months.delete_all
      expect { household.current_month! }.to change(Month, :count).by(1)
    end

    it "current_month! returns the existing open month" do
      expect(household.current_month!).to eq(household.current_month)
    end
  end

  describe "#owner" do
    it "returns the owner user" do
      owner = create(:user, :owner, household: household)
      create(:user, household: household)
      expect(household.owner).to eq(owner)
    end
  end
end
