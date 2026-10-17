require "rails_helper"

RSpec.describe Month do
  let(:household) { create(:household) }

  it { is_expected.to belong_to(:household) }
  it { is_expected.to have_many(:bucket_allocations).dependent(:destroy) }
  it { is_expected.to have_many(:income_entries).dependent(:destroy) }
  it { is_expected.to have_many(:expenses).dependent(:delete_all) }
  it { is_expected.to define_enum_for(:status).with_values(open: 0, closed: 1) }

  describe "validations" do
    it "requires starts_on to be the first day of a month" do
      month = build(:month, household: household, starts_on: Date.new(2026, 9, 15))
      expect(month).not_to be_valid
      expect(month.errors[:starts_on]).to include("must be the first day of a month")
    end

    it "is unique per household and period" do
      month = build(:month, household: household, starts_on: household.current_month.starts_on)
      expect(month).not_to be_valid
    end

    it "allows the same period in different households" do
      other = create(:household)
      expect(other.current_month.starts_on).to eq(household.current_month.starts_on)
    end

    it "only allows one open month per household (database constraint)" do
      second_open = build(:month, household: household, starts_on: 2.months.ago.to_date.beginning_of_month,
                                  status: :open, closed_at: nil)
      expect { second_open.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe ".open_for!" do
    it "snapshots active income sources' expected amounts, without real amounts" do
      create(:income_source, household: household, name: "Job", expected_amount: "2000.00")
      create(:income_source, household: household, name: "Gone").archive!
      household.current_month.update!(status: :closed)

      month = described_class.open_for!(household, Date.new(2030, 1, 1))

      expect(month.income_entries.map { |e| [ e.income_source.name, e.expected_amount, e.real_amount ] })
        .to contain_exactly([ "Job", 2000, nil ])
    end

    it "adds an expected copy of each active recurring expense in an active bucket" do
      netflix = create(:recurring_expense, household: household, description: "Netflix")
      create(:recurring_expense, household: household, description: "Old gym").stop!
      removed_bucket = create(:bucket, household: household)
      create(:recurring_expense, household: household, bucket: removed_bucket, description: "Orphan")
      removed_bucket.update_column(:archived_at, Time.current)
      household.current_month.update!(status: :closed)

      month = described_class.open_for!(household, Date.new(2030, 1, 1))

      expect(month.expenses.map { [ it.description, it.status, it.recurring_expense ] })
        .to eq([ [ "Netflix", "expected", netflix ] ])
    end

    it "skips a purchase's monthly payment when nothing is left to pay" do
      purchase = create(:purchase, household: household, total_amount: "100.00", paid_amount: "100.00")
      create(:recurring_expense, household: household, purchase: purchase, description: "Done")
      household.current_month.update!(status: :closed)

      expect(described_class.open_for!(household, Date.new(2030, 1, 1)).expenses).to be_empty
    end

    it "snapshots active buckets' monthly amounts as allocations" do
      create(:bucket, household: household, name: "Savings", monthly_amount: "1000.00")
      create(:bucket, household: household, name: "Day to day", monthly_amount: "750.50")
      create(:bucket, household: household, name: "Old").archive!
      household.current_month.update!(status: :closed)

      month = described_class.open_for!(household, Date.new(2030, 1, 20))

      expect(month.starts_on).to eq(Date.new(2030, 1, 1))
      expect(month.bucket_allocations.map { |a| [ a.bucket.name, a.amount ] })
        .to contain_exactly([ "Savings", 1000.00 ], [ "Day to day", 750.50 ])
    end
  end

  describe "#needs_closing?" do
    let(:month) { household.current_month }

    it "is false during the month itself" do
      expect(month.needs_closing?(month.starts_on + 20.days)).to be(false)
    end

    it "is true once the calendar has moved on" do
      expect(month.needs_closing?(month.starts_on.next_month)).to be(true)
    end

    it "is false for closed months" do
      month.update!(status: :closed)
      expect(month.needs_closing?(month.starts_on.next_month)).to be(false)
    end
  end

  it "#ends_on is the last day of the month" do
    month = build(:month, starts_on: Date.new(2028, 2, 1))
    expect(month.ends_on).to eq(Date.new(2028, 2, 29))
  end

  it "#total_allocated sums the month's allocations exactly" do
    create(:bucket, household: household, monthly_amount: "0.10")
    create(:bucket, household: household, monthly_amount: "0.20")
    expect(household.current_month.total_allocated).to eq(BigDecimal("0.30"))
  end
  describe "income totals" do
    let(:month) { household.current_month }

    before do
      create(:income_source, household: household, name: "Job", expected_amount: "2000.00")
      create(:income_source, household: household, name: "Freelance", expected_amount: "400.00")
      create(:bucket, household: household, monthly_amount: "1500.00")
      month.income_entries.joins(:income_source).find_by!(income_sources: { name: "Job" }).update!(real_amount: "2100.00")
    end

    it "sums expected income from all entries" do
      expect(month.expected_income).to eq(2400)
    end

    it "sums real income only from received entries" do
      expect(month.real_income).to eq(2100)
    end

    it "computes unallocated as expected income minus allocations" do
      expect(month.unallocated).to eq(900)
    end

    it "goes negative when over-allocated" do
      create(:bucket, household: household, monthly_amount: "1000.00")
      expect(month.unallocated).to eq(-100)
    end
  end
  describe "expense totals" do
    let(:month) { household.current_month }
    let(:bucket) { create(:bucket, household: household, monthly_amount: "1000.00") }

    before do
      create(:expense, household: household, bucket: bucket, amount: "40.50")
      create(:expense, household: household, bucket: bucket, amount: "9.50")
      create(:expense, :expected, household: household, bucket: bucket, amount: "10.00")
    end

    it "separates confirmed spending from expected expenses" do
      expect(month.total_spent).to eq(50)
      expect(month.total_expected_expenses).to eq(10)
    end

    it "computes what is left in the buckets after confirmed spending" do
      expect(month.left_to_spend).to eq(950)
    end
  end
end
