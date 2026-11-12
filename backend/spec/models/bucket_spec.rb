require "rails_helper"

RSpec.describe Bucket do
  let(:household) { create(:household) }
  let(:current_month) { household.current_month }

  describe "associations and validations" do
    subject { build(:bucket, household: household) }

    it { is_expected.to belong_to(:household) }
    it { is_expected.to have_many(:bucket_allocations).dependent(:restrict_with_error) }
    it { is_expected.to have_many(:expenses).dependent(:restrict_with_error) }
    it { is_expected.to have_many(:recurring_expenses).dependent(:restrict_with_error) }
    it { is_expected.to define_enum_for(:kind).with_values(spending: 0, savings: 1) }
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_length_of(:name).is_at_most(50) }

    it "rejects negative and non-numeric amounts" do
      expect(build(:bucket, monthly_amount: "-1")).not_to be_valid
      expect(build(:bucket, monthly_amount: "abc")).not_to be_valid
    end

    it "rejects amounts beyond decimal(12,2)" do
      expect(build(:bucket, monthly_amount: "10000000000")).not_to be_valid
    end

    it "squishes the name" do
      expect(build(:bucket, name: "  Day   to day ").name).to eq("Day to day")
    end
  end

  describe "name uniqueness" do
    before { create(:bucket, household: household, name: "Savings") }

    it "is case-insensitive among active buckets" do
      expect(build(:bucket, household: household, name: "savings")).not_to be_valid
    end

    it "allows reusing the name of an archived bucket" do
      household.buckets.first.archive!
      expect(build(:bucket, household: household, name: "Savings")).to be_valid
    end

    it "allows the same name in another household" do
      expect(build(:bucket, name: "Savings")).to be_valid
    end
  end

  describe "color" do
    it "gets the first color not used by an active bucket" do
      first = create(:bucket, household: household)
      second = create(:bucket, household: household)
      first.archive!
      third = create(:bucket, household: household)

      expect([ first.color, second.color, third.color ]).to eq(%w[teal blue teal])
    end

    it "cycles through the palette once every color is taken" do
      buckets = Array.new(Bucket::COLORS.size + 1) { create(:bucket, household: household) }
      expect(buckets.map(&:color)).to eq(Bucket::COLORS + [ "teal" ])
    end

    it "keeps an explicit color and only accepts palette colors" do
      expect(create(:bucket, household: household, color: "pink").color).to eq("pink")
      expect(build(:bucket, household: household, color: "red")).not_to be_valid
    end

    it "does not crash without a household" do
      bucket = described_class.new(name: "Orphan")
      expect(bucket).not_to be_valid
      expect(bucket.color).to be_nil
    end
  end

  describe "creation" do
    it "is allocated in the current open month with its monthly amount" do
      bucket = create(:bucket, household: household, monthly_amount: "1000.00")
      expect(current_month.bucket_allocations.find_by(bucket: bucket).amount).to eq(1000)
    end

    it "keeps an explicit position" do
      expect(create(:bucket, household: household, position: 5).position).to eq(5)
    end

    it "is allocated exactly once for a household that had no open month (legacy data)" do
      household.months.delete_all
      bucket = create(:bucket, household: household, monthly_amount: "300.00")
      expect(household.current_month.bucket_allocations.where(bucket: bucket).pluck(:amount)).to eq([ 300 ])
    end

    it "is appended at the end" do
      first = create(:bucket, household: household)
      second = create(:bucket, household: household)
      expect(second.position).to eq(first.position + 1)
    end
  end

  describe "#update_with_current_month!" do
    let!(:bucket) { create(:bucket, household: household, monthly_amount: "500.00") }

    it "updates the current month's allocation by default" do
      bucket.update_with_current_month!({ monthly_amount: "600.00" })
      expect(bucket.current_allocation.amount).to eq(600)
    end

    it "leaves the current month alone when asked" do
      bucket.update_with_current_month!({ monthly_amount: "600.00" }, apply_to_current_month: false)
      expect(bucket.reload.monthly_amount).to eq(600)
      expect(bucket.current_allocation.amount).to eq(500)
    end

    it "does not touch an allocation that was adjusted when the amount didn't change" do
      bucket.current_allocation.update!(amount: "450.00")
      bucket.update_with_current_month!({ name: "Renamed" })
      expect(bucket.current_allocation.amount).to eq(450)
    end

    it "keeps last month's carry-over on top of the new amount" do
      bucket.current_allocation.receive_carry!(BigDecimal("200"))
      bucket.update_with_current_month!({ monthly_amount: "600.00" })
      expect(bucket.current_allocation).to have_attributes(amount: 800, carried_over: 200)

      bucket.current_allocation.receive_carry!(BigDecimal("-1000"))
      bucket.update_with_current_month!({ monthly_amount: "100.00" })
      expect(bucket.current_allocation.amount).to eq(0)
    end

    it "never rewrites closed months" do
      Months::Close.call(current_month, today: current_month.starts_on.next_month)
      old_allocation = current_month.bucket_allocations.find_by(bucket: bucket)

      bucket.update_with_current_month!({ monthly_amount: "900.00" })

      expect(old_allocation.reload.amount).to eq(500)
      expect(bucket.current_allocation.amount).to eq(900)
    end
  end

  describe "for_receipts" do
    it "is held by one bucket at a time, and only a spending one" do
      first = create(:bucket, household: household, for_receipts: true)
      second = create(:bucket, household: household)
      other_household = create(:bucket, for_receipts: true)

      second.update!(for_receipts: true)

      expect(first.reload.for_receipts).to be(false)
      expect(other_household.reload.for_receipts).to be(true)
      savings = build(:bucket, :savings, household: household, for_receipts: true)
      expect(savings).not_to be_valid
      expect(savings.errors[:for_receipts]).to be_present
    end
  end

  describe "#archive!" do
    let!(:bucket) { create(:bucket, household: household) }

    it "refuses while the current month has expenses in it" do
      create(:expense, household: household, bucket: bucket)
      expect { bucket.archive! }.to raise_error(ActiveRecord::RecordInvalid, /has expenses this month/)
      expect(bucket.reload).not_to be_archived
    end

    it "stops its recurring expenses" do
      recurring = create(:recurring_expense, household: household, bucket: bucket)
      bucket.archive!
      expect(recurring.reload).not_to be_active
    end

    it "stops receiving receipts" do
      bucket.update!(for_receipts: true)
      bucket.archive!
      expect(bucket.reload.for_receipts).to be(false)
    end

    it "soft-deletes and removes it from the current month only" do
      past = create(:month, household: household, starts_on: current_month.starts_on.prev_month)
      create(:bucket_allocation, month: past, bucket: bucket)

      bucket.archive!

      expect(bucket.reload).to be_archived
      expect(described_class.active).not_to include(bucket)
      expect(current_month.bucket_allocations.where(bucket: bucket)).to be_empty
      expect(past.bucket_allocations.where(bucket: bucket)).to exist
    end
  end
end
