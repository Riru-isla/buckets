require "rails_helper"

RSpec.describe IncomeSource do
  let(:household) { create(:household) }
  let(:current_month) { household.current_month }

  describe "associations and validations" do
    subject { build(:income_source, household: household) }

    it { is_expected.to belong_to(:household) }
    it { is_expected.to have_many(:income_entries).dependent(:restrict_with_error) }
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_length_of(:name).is_at_most(50) }

    it "rejects negative, non-numeric and oversized amounts" do
      expect(build(:income_source, expected_amount: "-1")).not_to be_valid
      expect(build(:income_source, expected_amount: "abc")).not_to be_valid
      expect(build(:income_source, expected_amount: "10000000000")).not_to be_valid
    end

    it "is unique by name among active sources (case-insensitive)" do
      create(:income_source, household: household, name: "Main job")
      expect(build(:income_source, household: household, name: "main JOB")).not_to be_valid
    end

    it "allows reusing an archived source's name" do
      create(:income_source, household: household, name: "Main job").archive!
      expect(build(:income_source, household: household, name: "Main job")).to be_valid
    end
  end

  describe "creation" do
    it "adds an entry with its expected amount to the current month" do
      source = create(:income_source, household: household, expected_amount: "2400.00")
      expect(source.current_entry).to have_attributes(expected_amount: 2400, real_amount: nil)
    end

    it "is appended after existing sources, independently of buckets" do
      create(:bucket, household: household)
      create(:bucket, household: household)
      first = create(:income_source, household: household)
      second = create(:income_source, household: household)
      expect([ first.position, second.position ]).to eq([ 0, 1 ])
    end

    it "is added exactly once for a household that had no open month (legacy data)" do
      household.months.delete_all
      source = create(:income_source, household: household)
      expect(household.current_month.income_entries.where(income_source: source).count).to eq(1)
    end
  end

  describe "#update_with_current_month!" do
    let!(:source) { create(:income_source, household: household, expected_amount: "2000.00") }

    it "updates the current month's expected amount by default" do
      source.update_with_current_month!({ expected_amount: "2200.00" })
      expect(source.current_entry.expected_amount).to eq(2200)
    end

    it "leaves the current month alone when asked" do
      source.update_with_current_month!({ expected_amount: "2200.00" }, apply_to_current_month: false)
      expect(source.reload.expected_amount).to eq(2200)
      expect(source.current_entry.expected_amount).to eq(2000)
    end

    it "keeps a month-specific adjustment when the amount didn't change" do
      source.current_entry.update!(expected_amount: "1800.00")
      source.update_with_current_month!({ name: "Job" })
      expect(source.current_entry.expected_amount).to eq(1800)
    end
  end

  describe "#archive!" do
    let!(:source) { create(:income_source, household: household) }

    it "removes the source from the current month when nothing was received" do
      source.archive!
      expect(source.reload).to be_archived
      expect(current_month.income_entries.where(income_source: source)).to be_empty
    end

    it "keeps the current month's entry when money was already received" do
      source.current_entry.update!(real_amount: "2000.00")
      source.archive!
      expect(current_month.income_entries.find_by(income_source: source).real_amount).to eq(2000)
    end

    it "keeps past months untouched" do
      past = create(:month, household: household, starts_on: current_month.starts_on.prev_month)
      create(:income_entry, month: past, income_source: source)
      source.archive!
      expect(past.income_entries.where(income_source: source)).to exist
    end
  end
end
