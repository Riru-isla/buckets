require "rails_helper"

RSpec.describe PurgeRejectedReceiptsJob do
  include ActiveJob::TestHelper

  it "deletes receipts rejected more than a week ago, with their photos" do
    old = create(:receipt, status: :rejected, rejected_at: 8.days.ago)
    recent = create(:receipt, status: :rejected, rejected_at: 2.days.ago)
    blob = old.photo.blob

    perform_enqueued_jobs { described_class.perform_now }

    expect(Receipt.all).to eq([ recent ])
    expect(ActiveStorage::Blob.exists?(blob.id)).to be(false)
  end

  it "is scheduled daily in production" do
    expect(YAML.load_file(Rails.root.join("config/recurring.yml")).dig("production", "purge_rejected_receipts"))
      .to include("class" => "PurgeRejectedReceiptsJob", "schedule" => "every day at 4am")
  end
end
