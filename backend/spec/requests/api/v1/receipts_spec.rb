require "rails_helper"

RSpec.describe "/api/v1/receipts" do
  include ActiveJob::TestHelper

  let(:household) { create(:household) }
  let(:user) { create(:user, household: household) }
  let(:headers) { auth_headers(user) }
  let(:photo) { fixture_file_upload("receipt.png", "image/png") }

  it "takes a photo and reads it in the background" do
    expect { post "/api/v1/receipts", params: { photo: photo }, headers: headers }
      .to have_enqueued_job(ReadReceiptJob).with(Receipt.last || anything)

    expect(response).to have_http_status(:accepted)
    receipt = household.receipts.sole
    expect(json["receipt"]).to include("id" => receipt.id, "status" => "reading", "proposal" => nil)
    expect(receipt.created_by).to eq(user)
    expect(receipt.photo).to be_attached
  end

  it "refuses uploads without a photo or that aren't images" do
    post "/api/v1/receipts", headers: headers
    expect(response).to have_http_status(:bad_request)

    post "/api/v1/receipts", params: { photo: fixture_file_upload("not-an-image.txt", "text/plain") }, headers: headers
    expect(json.dig("error", "details", "photo")).to include("must be an image")
    expect(household.receipts).to be_empty
  end

  it "lists the household's receipts, newest first, and shows one" do
    old = create(:receipt, :to_review, household: household, created_at: 1.day.ago)
    recent = create(:receipt, household: household)
    create(:receipt)

    get "/api/v1/receipts", headers: headers
    expect(json["receipts"].map { it["id"] }).to eq([ recent.id, old.id ])
    expect(json["receipts"].last).to include("status" => "to_review", "provider" => "local", "model" => "qwen",
                                             "proposal" => include("amount" => "15.25"))

    get "/api/v1/receipts/#{old.id}", headers: headers
    expect(json.dig("receipt", "id")).to eq(old.id)
  end

  it "serves the photo only to the household" do
    receipt = create(:receipt, household: household)

    get "/api/v1/receipts/#{receipt.id}/photo", headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/png")
    expect(response.body.bytesize).to eq(File.size(Rails.root.join("spec/fixtures/files/receipt.png")))

    get "/api/v1/receipts/#{create(:receipt).id}/photo", headers: headers
    expect(response).to have_http_status(:not_found)
    get "/api/v1/receipts/#{receipt.id}/photo"
    expect(response).to have_http_status(:unauthorized)
  end

  it "reads a receipt again, optionally with another model" do
    receipt = create(:receipt, :to_review, household: household)

    expect { post "/api/v1/receipts/#{receipt.id}/read", params: { provider: "claude" }, headers: headers, as: :json }
      .to have_enqueued_job(ReadReceiptJob).with(receipt, "claude")
    expect(response).to have_http_status(:accepted)
    expect(receipt.reload).to be_reading

    receipt.update!(status: :failed, error: "unreadable")
    expect { post "/api/v1/receipts/#{receipt.id}/read", headers: headers, as: :json }
      .to have_enqueued_job(ReadReceiptJob).with(receipt, nil)
    expect(receipt.reload).to have_attributes(status: "reading", error: nil)
  end

  it "only reads again receipts to review or that failed, with a model that exists" do
    receipt = create(:receipt, :to_review, household: household)
    post "/api/v1/receipts/#{receipt.id}/read", params: { provider: "gpt-9" }, headers: headers, as: :json
    expect(json.dig("error", "code")).to eq("invalid_provider")

    receipt.update!(status: :accepted)
    post "/api/v1/receipts/#{receipt.id}/read", headers: headers, as: :json
    expect(json.dig("error", "code")).to eq("not_readable")
    expect(enqueued_jobs.map { it["job_class"] }).not_to include("ReadReceiptJob")
  end

  it "limits uploads and re-reads to 30 a minute per user" do
    receipt = create(:receipt, household: household, status: :accepted)
    30.times { post "/api/v1/receipts/#{receipt.id}/read", headers: headers, as: :json }
    expect(response).to have_http_status(:unprocessable_content)

    post "/api/v1/receipts/#{receipt.id}/read", headers: headers, as: :json
    expect(response).to have_http_status(:too_many_requests)
  end

  it "rejects a receipt's proposal" do
    receipt = create(:receipt, :to_review, household: household)
    post "/api/v1/receipts/#{receipt.id}/reject", headers: headers
    expect(json.dig("receipt", "status")).to eq("rejected")

    post "/api/v1/receipts/#{receipt.id}/reject", headers: headers
    expect(json.dig("error", "code")).to eq("not_rejectable")
  end

  it "accepts a receipt by creating its expense" do
    receipt = create(:receipt, :to_review, household: household)
    bucket = create(:bucket, household: household)
    expense = { bucket_id: bucket.id, category_id: household.categories.first.id, description: "Supermercado Ejemplo",
                amount: "15.25", status: "confirmed", spent_on: Date.current.iso8601 }

    post "/api/v1/expenses", params: expense.merge(receipt_id: receipt.id), headers: headers, as: :json

    expect(response).to have_http_status(:created)
    expect(receipt.reload).to have_attributes(status: "accepted", expense_id: json.dig("expense", "id"))

    post "/api/v1/expenses", params: expense.merge(receipt_id: receipt.id), headers: headers, as: :json
    expect(response).to have_http_status(:not_found)
    expect(household.expenses.count).to eq(1)
  end
end
