require "rails_helper"

RSpec.describe "/api/v1/recurring_expenses" do
  let(:household) { create(:household) }
  let(:headers) { auth_headers(create(:user, household: household)) }
  let!(:netflix) { create(:recurring_expense, household: household, description: "Netflix", tag_names: %w[tv]) }

  it "lists active recurring expenses" do
    create(:recurring_expense, household: household, description: "Old gym").stop!
    create(:recurring_expense, description: "Not mine")

    get "/api/v1/recurring_expenses", headers: headers

    expect(json["recurring_expenses"].sole).to include("description" => "Netflix", "amount" => "10.00",
                                                       "tags" => %w[tv], "active" => true,
                                                       "bucket_color" => netflix.bucket.color)
  end

  it "updates future months' amount and tags" do
    patch "/api/v1/recurring_expenses/#{netflix.id}", params: { amount: "12.99", tags: [ "TV", "family" ] },
                                                      headers: headers, as: :json
    expect(json["recurring_expense"]).to include("amount" => "12.99", "tags" => %w[tv family])
  end

  it "keeps tags when not sent" do
    patch "/api/v1/recurring_expenses/#{netflix.id}", params: { description: "Netflix 4K" }, headers: headers, as: :json
    expect(json["recurring_expense"]).to include("description" => "Netflix 4K", "tags" => %w[tv])
  end

  it "validates" do
    patch "/api/v1/recurring_expenses/#{netflix.id}", params: { amount: "0" }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "stops repeating" do
    delete "/api/v1/recurring_expenses/#{netflix.id}", headers: headers
    expect(json.dig("recurring_expense", "active")).to be(false)

    delete "/api/v1/recurring_expenses/#{netflix.id}", headers: headers
    expect(response).to have_http_status(:not_found)
  end

  it "returns 404 for another household's recurring expense" do
    delete "/api/v1/recurring_expenses/#{create(:recurring_expense).id}", headers: headers
    expect(response).to have_http_status(:not_found)
  end
end
