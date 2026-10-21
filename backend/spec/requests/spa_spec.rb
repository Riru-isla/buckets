require "rails_helper"

RSpec.describe "The built web app" do
  # Its own folder: the real public/app.html is production's built app.
  let(:public_dir) { Pathname(Dir.mktmpdir) }
  let(:page) { public_dir.join("app.html") }

  before { allow(Rails).to receive(:public_path).and_return(public_dir) }
  after { FileUtils.rm_rf(public_dir) }

  it "serves the app's page for its screens, never cached" do
    File.write(page, "<html>Buckets</html>")

    [ "/", "/receipts", "/purchases/3" ].each do |path|
      get path, headers: { "Accept" => "text/html" }
      expect(response).to have_http_status(:ok)
      expect(response.body).to eq("<html>Buckets</html>")
      expect(response.headers["Cache-Control"]).to eq("no-cache")
    end
  end

  it "is missing until the app is built, and never answers for the API" do
    get "/receipts", headers: { "Accept" => "text/html" }
    expect(response).to have_http_status(:not_found)

    File.write(page, "<html>Buckets</html>")
    get "/api/v1/nope", headers: { "Accept" => "text/html" }
    expect(response.body).not_to include("Buckets")
    get "/receipts", headers: { "Accept" => "application/json" }
    expect(response.body).not_to include("Buckets")
  end
end
