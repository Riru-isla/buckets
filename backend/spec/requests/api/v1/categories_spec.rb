require "rails_helper"

RSpec.describe "/api/v1/categories" do
  let(:household) { create(:household) }
  let(:headers) { auth_headers(create(:user, household: household)) }
  let(:hobbies) { household.categories.find_by!(name: "Hobbies") }

  it "lists the household's active categories in order; archived on request" do
    hobbies.archive!
    create(:category, name: "Not mine")

    get "/api/v1/categories", headers: headers
    expect(json["categories"].map { it["name"] }).to eq(Category::DEFAULTS - [ "Hobbies" ])

    get "/api/v1/categories", params: { include_archived: true }, headers: headers
    expect(json["categories"].size).to eq(Category::DEFAULTS.size)
  end

  it "creates a category at the end" do
    post "/api/v1/categories", params: { name: "Pets" }, headers: headers, as: :json
    expect(response).to have_http_status(:created)
    expect(json["category"]).to include("name" => "Pets", "position" => Category::DEFAULTS.size + 1, "archived" => false)
  end

  it "rejects duplicates" do
    post "/api/v1/categories", params: { name: "groceries" }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "renames and reorders" do
    patch "/api/v1/categories/#{hobbies.id}", params: { name: "Warhammer", position: 0 }, headers: headers, as: :json
    expect(json["category"]).to include("name" => "Warhammer", "position" => 0)
  end

  it "archives instead of deleting" do
    delete "/api/v1/categories/#{hobbies.id}", headers: headers
    expect(json.dig("category", "archived")).to be(true)
    expect(Category.exists?(hobbies.id)).to be(true)
  end

  it "returns 404 for another household's or archived categories" do
    patch "/api/v1/categories/#{create(:category).id}", params: { name: "X" }, headers: headers, as: :json
    expect(response).to have_http_status(:not_found)

    hobbies.archive!
    delete "/api/v1/categories/#{hobbies.id}", headers: headers
    expect(response).to have_http_status(:not_found)
  end
end
