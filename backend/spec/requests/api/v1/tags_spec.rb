require "rails_helper"

RSpec.describe "/api/v1/tags" do
  let(:household) { create(:household) }
  let(:headers) { auth_headers(create(:user, household: household)) }
  let(:bucket) { create(:bucket, household: household) }

  describe "GET /" do
    it "lists the household's tags with how often they're used, most used first" do
      create(:expense, household: household, bucket: bucket, tag_names: %w[warhammer gift])
      create(:expense, household: household, bucket: bucket, tag_names: %w[warhammer])
      unused = create(:tag, household: household, name: "unused")
      create(:tag, name: "not-mine")

      get "/api/v1/tags", headers: headers

      expect(json["tags"].map { it.slice("name", "expenses_count") }).to eq([
        { "name" => "warhammer", "expenses_count" => 2 },
        { "name" => "gift", "expenses_count" => 1 },
        { "name" => "unused", "expenses_count" => 0 }
      ])
      expect(json["tags"].last["id"]).to eq(unused.id)
    end
  end

  describe "POST /" do
    it "creates a normalized tag" do
      post "/api/v1/tags", params: { name: " #Holidays " }, headers: headers, as: :json
      expect(response).to have_http_status(:created)
      expect(json["tag"]).to include("name" => "holidays", "expenses_count" => 0)
    end

    it "rejects duplicates and missing names" do
      create(:tag, household: household, name: "gift")
      post "/api/v1/tags", params: { name: "Gift" }, headers: headers, as: :json
      expect(json.dig("error", "code")).to eq("validation_failed")

      post "/api/v1/tags", params: {}, headers: headers, as: :json
      expect(json.dig("error", "code")).to eq("parameter_missing")
    end
  end

  describe "PATCH /:id" do
    let!(:expense) { create(:expense, household: household, bucket: bucket, tag_names: %w[warhamer]) }
    let(:typo) { household.tags.find_by!(name: "warhamer") }

    it "renames the tag everywhere" do
      patch "/api/v1/tags/#{typo.id}", params: { name: "miniatures" }, headers: headers, as: :json
      expect(json["tag"]).to eq("id" => typo.id, "name" => "miniatures", "expenses_count" => 1)
      expect(expense.reload.tag_names).to eq(%w[miniatures])
    end

    it "returns the tag it was merged into" do
      kept = create(:tag, household: household, name: "warhammer")
      patch "/api/v1/tags/#{typo.id}", params: { name: "warhammer" }, headers: headers, as: :json
      expect(json["tag"]).to eq("id" => kept.id, "name" => "warhammer", "expenses_count" => 1)
    end

    it "validates the new name" do
      patch "/api/v1/tags/#{typo.id}", params: { name: "x" * 31 }, headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 404 for another household's tag" do
      foreign = create(:tag, name: "theirs")
      patch "/api/v1/tags/#{foreign.id}", params: { name: "mine" }, headers: headers, as: :json
      expect(response).to have_http_status(:not_found)
      expect(foreign.reload.name).to eq("theirs")
    end
  end

  describe "GET /:id/expenses" do
    it "lists every expense with the tag across months, newest first" do
      old = create(:expense, household: household, bucket: bucket, description: "Paints",
                             spent_on: household.current_month.starts_on + 3, tag_names: %w[warhammer])
      Months::Close.call(household.current_month, today: household.current_month.starts_on.next_month)
      recent = create(:expense, household: household, bucket: bucket, description: "Games Workshop",
                                spent_on: household.current_month.starts_on + 1, tag_names: %w[warhammer gift])
      create(:expense, household: household, bucket: bucket, description: "Mercadona", tag_names: %w[food])
      tag = household.tags.find_by!(name: "warhammer")

      get "/api/v1/tags/#{tag.id}/expenses", headers: headers

      expect(json["expenses"].map { it["id"] }).to eq([ recent.id, old.id ])
      expect(json["expenses"].first).to include("description" => "Games Workshop", "tags" => %w[gift warhammer])
    end

    it "returns 404 for another household's tag" do
      get "/api/v1/tags/#{create(:tag).id}/expenses", headers: headers
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "DELETE /:id" do
    it "removes the tag from every expense, keeping the expenses" do
      expense = create(:expense, household: household, bucket: bucket, tag_names: %w[gift])
      tag = household.tags.find_by!(name: "gift")

      delete "/api/v1/tags/#{tag.id}", headers: headers

      expect(response).to have_http_status(:no_content)
      expect(expense.reload.tag_names).to eq([])
    end

    it "returns 404 for another household's tag" do
      foreign = create(:tag)
      delete "/api/v1/tags/#{foreign.id}", headers: headers
      expect(response).to have_http_status(:not_found)
      expect(Tag.exists?(foreign.id)).to be(true)
    end
  end
end
