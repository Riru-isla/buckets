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

  it "lists the newest first" do
    old = create(:receipt, created_at: 2.days.ago)
    recent = create(:receipt, household: old.household)
    expect(old.household.receipts.newest_first).to eq([ recent, old ])
  end
end
