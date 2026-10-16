require "rails_helper"

RSpec.describe BucketAllocation do
  let(:household) { create(:household) }
  let!(:bucket) { create(:bucket, household: household) }
  let(:allocation) { household.current_month.bucket_allocations.find_by!(bucket: bucket) }

  it { is_expected.to belong_to(:month) }
  it { is_expected.to belong_to(:bucket) }

  it "rejects negative amounts" do
    allocation.amount = "-0.01"
    expect(allocation).not_to be_valid
  end

  it "is unique per month and bucket" do
    duplicate = build(:bucket_allocation, month: household.current_month, bucket: bucket)
    expect(duplicate).not_to be_valid
  end

  it "rejects a bucket from another household" do
    foreign = build(:bucket_allocation, month: household.current_month, bucket: create(:bucket))
    expect(foreign).not_to be_valid
    expect(foreign.errors[:bucket]).to include("must belong to the same household as the month")
  end

  it "cannot be changed once the month is closed" do
    allocation = self.allocation
    allocation.month.update!(status: :closed)
    expect(allocation.reload.update(amount: "1.00")).to be(false)
    expect(allocation.errors[:month]).to include("is closed and can no longer be changed")
  end

  it "reports a missing month instead of crashing" do
    allocation.month = nil
    expect(allocation).not_to be_valid
    expect(allocation.errors[:month]).to include("must exist")
  end

  it { is_expected.to belong_to(:leftover_target_bucket).class_name("Bucket").optional }

  it "only accepts known leftover actions" do
    allocation.leftover_action = "spend_it"
    expect(allocation).not_to be_valid
    allocation.leftover_action = "to_savings"
    expect(allocation).to be_valid
  end

  describe "#spent and #leftover" do
    it "count confirmed expenses of this bucket in this month only" do
      create(:expense, household: household, bucket: bucket, amount: "30.00")
      create(:expense, :expected, household: household, bucket: bucket, amount: "50.00")
      create(:expense, household: household, amount: "70.00")

      expect(allocation.spent).to eq(30)
      expect(allocation.leftover).to eq(allocation.amount - 30)
    end
  end

  describe "#receive_carry!" do
    it "adds a leftover to the amount and remembers it" do
      allocation.receive_carry!(BigDecimal("200"))
      allocation.receive_carry!(BigDecimal("-50"))
      expect(allocation.reload).to have_attributes(amount: 650, carried_over: 150)
    end

    it "never goes below zero" do
      allocation.receive_carry!(BigDecimal("-900"))
      expect(allocation.reload).to have_attributes(amount: 0, carried_over: -900)
    end
  end
end
