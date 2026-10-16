require "rails_helper"

RSpec.describe "GET /api/v1/tags" do
  let(:household) { create(:household) }
  let(:bucket) { create(:bucket, household: household) }

  it "lists the household's tags, most used first" do
    create(:expense, household: household, bucket: bucket, tag_names: %w[warhammer gift])
    create(:expense, household: household, bucket: bucket, tag_names: %w[warhammer])
    create(:tag, household: household, name: "unused")
    create(:tag, name: "not-mine")

    get "/api/v1/tags", headers: auth_headers(create(:user, household: household))

    expect(json["tags"]).to eq(%w[warhammer gift unused])
  end
end
