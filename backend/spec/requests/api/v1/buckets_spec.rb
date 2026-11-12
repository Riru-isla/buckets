require "rails_helper"

RSpec.describe "/api/v1/buckets" do
  let(:household) { create(:household) }
  let(:user) { create(:user, household: household) }
  let(:headers) { auth_headers(user) }

  describe "GET /" do
    it "lists active buckets in order; archived only on request" do
      create(:bucket, household: household, name: "Savings")
      create(:bucket, household: household, name: "Day to day")
      create(:bucket, household: household, name: "Old").archive!
      create(:bucket, name: "Not mine")

      get "/api/v1/buckets", headers: headers
      expect(json["buckets"].map { it["name"] }).to eq([ "Savings", "Day to day" ])

      get "/api/v1/buckets", params: { include_archived: "true" }, headers: headers
      expect(json["buckets"].map { it["name"] }).to eq([ "Savings", "Day to day", "Old" ])
    end
  end

  describe "GET /:id" do
    it "shows a bucket" do
      bucket = create(:bucket, household: household, monthly_amount: "1000")
      get "/api/v1/buckets/#{bucket.id}", headers: headers
      expect(json["bucket"]).to include("id" => bucket.id, "monthly_amount" => "1000.00", "archived" => false,
                                       "color" => "teal")
    end

    it "returns 404 for another household's bucket" do
      get "/api/v1/buckets/#{create(:bucket).id}", headers: headers
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST /" do
    it "creates the bucket and allocates it in the current month" do
      post "/api/v1/buckets", params: { name: "Day to day", kind: "spending", monthly_amount: "1000.50" },
                              headers: headers, as: :json

      expect(response).to have_http_status(:created)
      expect(json["bucket"]).to include("name" => "Day to day", "kind" => "spending", "monthly_amount" => "1000.50")
      expect(household.current_month.total_allocated).to eq(BigDecimal("1000.50"))
    end

    it "accepts numeric amounts without float drift" do
      post "/api/v1/buckets", params: { name: "Tiny", monthly_amount: 0.1 }, headers: headers, as: :json
      expect(json.dig("bucket", "monthly_amount")).to eq("0.10")
    end

    it "returns validation errors" do
      post "/api/v1/buckets", params: { name: "", monthly_amount: "-5" }, headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to include("name", "monthly_amount")
    end

    it "rejects unknown kinds" do
      post "/api/v1/buckets", params: { name: "X", kind: "magic" }, headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to include("kind")
    end

    it "ignores household_id from the client" do
      other = create(:household)
      post "/api/v1/buckets", params: { name: "Sneaky", household_id: other.id }, headers: headers, as: :json
      expect(Bucket.find(json.dig("bucket", "id")).household).to eq(household)
    end
  end

  describe "PATCH /:id" do
    let(:bucket) { create(:bucket, household: household, monthly_amount: "500.00") }

    it "updates the bucket and the current month's allocation by default" do
      patch "/api/v1/buckets/#{bucket.id}", params: { name: "Groceries", monthly_amount: "600" },
                                            headers: headers, as: :json

      expect(json["bucket"]).to include("name" => "Groceries", "monthly_amount" => "600.00")
      expect(bucket.current_allocation.amount).to eq(600)
    end

    it "can leave the current month untouched" do
      patch "/api/v1/buckets/#{bucket.id}", params: { monthly_amount: "600", apply_to_current_month: false },
                                            headers: headers, as: :json

      expect(bucket.reload.monthly_amount).to eq(600)
      expect(bucket.current_allocation.amount).to eq(500)
    end

    it "changes the color, rejecting unknown ones" do
      patch "/api/v1/buckets/#{bucket.id}", params: { color: "amber" }, headers: headers, as: :json
      expect(json.dig("bucket", "color")).to eq("amber")

      patch "/api/v1/buckets/#{bucket.id}", params: { color: "red" }, headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to include("color")
    end

    it "makes it the bucket for receipts" do
      patch "/api/v1/buckets/#{bucket.id}", params: { for_receipts: true }, headers: headers, as: :json
      expect(json["bucket"]).to include("for_receipts" => true)
    end

    it "updates the position" do
      patch "/api/v1/buckets/#{bucket.id}", params: { position: 7 }, headers: headers, as: :json
      expect(json.dig("bucket", "position")).to eq(7)
    end

    it "returns 404 for archived buckets" do
      bucket.archive!
      patch "/api/v1/buckets/#{bucket.id}", params: { name: "X" }, headers: headers, as: :json
      expect(response).to have_http_status(:not_found)
    end

    it "returns 404 for another household's bucket" do
      foreign = create(:bucket, name: "Theirs")
      patch "/api/v1/buckets/#{foreign.id}", params: { name: "Mine now" }, headers: headers, as: :json
      expect(response).to have_http_status(:not_found)
      expect(foreign.reload.name).to eq("Theirs")
    end
  end

  describe "DELETE /:id" do
    it "archives instead of deleting" do
      bucket = create(:bucket, household: household)

      expect { delete "/api/v1/buckets/#{bucket.id}", headers: headers }.not_to change(Bucket, :count)

      expect(response).to have_http_status(:ok)
      expect(json.dig("bucket", "archived")).to be(true)
      expect(household.current_month.bucket_allocations.where(bucket: bucket)).to be_empty
    end

    it "refuses while the bucket has expenses this month" do
      bucket = create(:bucket, household: household)
      create(:expense, household: household, bucket: bucket)

      delete "/api/v1/buckets/#{bucket.id}", headers: headers

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "message")).to include("has expenses this month")
      expect(bucket.reload).not_to be_archived
    end

    it "returns 404 for another household's bucket" do
      foreign = create(:bucket)
      delete "/api/v1/buckets/#{foreign.id}", headers: headers
      expect(response).to have_http_status(:not_found)
      expect(foreign.reload).not_to be_archived
    end
  end
end
