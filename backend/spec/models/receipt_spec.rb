require "rails_helper"

RSpec.describe Receipt do
  it { is_expected.to belong_to(:household) }
  it { is_expected.to belong_to(:created_by).class_name("User").optional }
  it { is_expected.to belong_to(:expense).optional }
  it { is_expected.to validate_length_of(:error).is_at_most(255) }

  it "defines its states" do
    expect(described_class.statuses).to eq("reading" => 0, "to_review" => 1, "accepted" => 2, "rejected" => 3, "failed" => 4)
    expect(build(:receipt)).to be_reading
  end

  it "needs a photo that is an image of at most 15 MB" do
    expect(build(:receipt, photo: nil)).not_to be_valid
    text = build(:receipt, photo: Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/not-an-image.txt"), "text/plain"))
    expect(text.tap(&:validate).errors[:photo]).to include("must be an image")

    stub_const("#{described_class}::MAX_PHOTO_SIZE", 10)
    expect(build(:receipt).tap(&:validate).errors[:photo]).to include("is too big (15 MB at most)")
  end

  describe "rejecting" do
    it "remembers when, and when it will be deleted for good" do
      receipt = create(:receipt, :to_review)
      travel_to(Time.zone.local(2026, 10, 21, 9)) { receipt.reject! }

      expect(receipt).to have_attributes(status: "rejected", rejected_at: Time.zone.local(2026, 10, 21, 9))
      expect(receipt.deleted_on).to eq(Date.new(2026, 10, 28))
      expect(build(:receipt, :to_review).deleted_on).to be_nil
      expect(build(:receipt, status: :rejected, rejected_at: nil).deleted_on).to be_nil
    end

    it "can be undone, back to where it was" do
      read = create(:receipt, :to_review).tap(&:reject!)
      unread = create(:receipt, status: :failed, error: "blurry").tap(&:reject!)

      read.restore!
      unread.restore!

      expect(read).to have_attributes(status: "to_review", rejected_at: nil)
      expect(unread).to have_attributes(status: "failed", error: "blurry")
    end

    it "expires after a week" do
      old = create(:receipt, status: :rejected, rejected_at: 8.days.ago)
      create(:receipt, status: :rejected, rejected_at: 6.days.ago)
      create(:receipt, :to_review, created_at: 1.month.ago)

      expect(described_class.expired_rejections).to eq([ old ])
    end
  end

  it "is stuck when still reading after 5 minutes, and can then be acted on" do
    reading = create(:receipt)
    expect(reading).not_to be_stuck
    expect(reading).not_to be_actionable

    travel 6.minutes do
      expect(reading).to be_stuck
      expect(reading).to be_actionable
      expect(create(:receipt, :to_review, household: reading.household)).not_to be_stuck
    end
    expect(build(:receipt, :to_review)).to be_actionable
    expect(build(:receipt, status: :accepted)).not_to be_actionable
  end

  it "is deleted with the expense it became" do
    receipt = create(:receipt, :to_review)
    expense = create(:expense, household: receipt.household)
    receipt.update!(status: :accepted, expense: expense)

    expect { expense.destroy! }.to change(described_class, :count).by(-1)
  end

  it "lists the newest first" do
    old = create(:receipt, created_at: 2.days.ago)
    recent = create(:receipt, household: old.household)
    expect(old.household.receipts.newest_first).to eq([ recent, old ])
  end
end
