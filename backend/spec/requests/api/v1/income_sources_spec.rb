require "rails_helper"

RSpec.describe "/api/v1/income_sources" do
  let(:household) { create(:household) }
  let(:user) { create(:user, household: household) }
  let(:headers) { auth_headers(user) }

  describe "GET /" do
    it "lists active sources in order; archived only on request" do
      create(:income_source, household: household, name: "Job")
      create(:income_source, household: household, name: "Freelance")
      create(:income_source, household: household, name: "Old").archive!
      create(:income_source, name: "Not mine")

      get "/api/v1/income_sources", headers: headers
      expect(json["income_sources"].map { it["name"] }).to eq(%w[Job Freelance])

      get "/api/v1/income_sources", params: { include_archived: "true" }, headers: headers
      expect(json["income_sources"].map { it["name"] }).to eq(%w[Job Freelance Old])
    end
  end

  describe "GET /:id" do
    it "shows a source" do
      source = create(:income_source, household: household, expected_amount: "2000")
      get "/api/v1/income_sources/#{source.id}", headers: headers
      expect(json["income_source"]).to include("id" => source.id, "expected_amount" => "2000.00", "archived" => false)
    end

    it "returns 404 for another household's source" do
      get "/api/v1/income_sources/#{create(:income_source).id}", headers: headers
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST /" do
    it "creates the source and adds it to the current month" do
      post "/api/v1/income_sources", params: { name: "Main job", expected_amount: "2000" }, headers: headers, as: :json

      expect(response).to have_http_status(:created)
      expect(json["income_source"]).to include("name" => "Main job", "expected_amount" => "2000.00")
      expect(household.current_month.expected_income).to eq(2000)
    end

    it "returns validation errors" do
      post "/api/v1/income_sources", params: { name: "", expected_amount: "-1" }, headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to include("name", "expected_amount")
    end

    it "ignores household_id from the client" do
      post "/api/v1/income_sources", params: { name: "Sneaky", household_id: create(:household).id },
                                     headers: headers, as: :json
      expect(IncomeSource.find(json.dig("income_source", "id")).household).to eq(household)
    end
  end

  describe "PATCH /:id" do
    let(:source) { create(:income_source, household: household, expected_amount: "2000.00") }

    it "updates the source and this month's expected amount by default" do
      patch "/api/v1/income_sources/#{source.id}", params: { name: "Job", expected_amount: "2100", position: 3 },
                                                   headers: headers, as: :json

      expect(json["income_source"]).to include("name" => "Job", "expected_amount" => "2100.00", "position" => 3)
      expect(source.current_entry.expected_amount).to eq(2100)
    end

    it "can leave the current month untouched" do
      patch "/api/v1/income_sources/#{source.id}", params: { expected_amount: "2100", apply_to_current_month: false },
                                                   headers: headers, as: :json
      expect(source.current_entry.expected_amount).to eq(2000)
    end

    it "returns 404 for archived or foreign sources" do
      source.archive!
      patch "/api/v1/income_sources/#{source.id}", params: { name: "X" }, headers: headers, as: :json
      expect(response).to have_http_status(:not_found)

      foreign = create(:income_source, name: "Theirs")
      patch "/api/v1/income_sources/#{foreign.id}", params: { name: "Mine" }, headers: headers, as: :json
      expect(response).to have_http_status(:not_found)
      expect(foreign.reload.name).to eq("Theirs")
    end
  end

  describe "DELETE /:id" do
    it "archives instead of deleting" do
      source = create(:income_source, household: household)

      expect { delete "/api/v1/income_sources/#{source.id}", headers: headers }.not_to change(IncomeSource, :count)

      expect(json.dig("income_source", "archived")).to be(true)
      expect(household.current_month.expected_income).to eq(0)
    end

    it "returns 404 for another household's source" do
      foreign = create(:income_source)
      delete "/api/v1/income_sources/#{foreign.id}", headers: headers
      expect(response).to have_http_status(:not_found)
      expect(foreign.reload).not_to be_archived
    end
  end
end
