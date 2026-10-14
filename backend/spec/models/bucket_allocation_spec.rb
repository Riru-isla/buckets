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
end
