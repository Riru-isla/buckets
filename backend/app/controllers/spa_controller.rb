# Serves the built web app (production): every page that isn't the API loads
# public/app.html and the app's own router shows the right screen. Not
# index.html, which the public file server would let browsers cache for a year
# (its assets are fingerprinted, the page itself must always be fresh).
class SpaController < ActionController::API
  def index
    page = Rails.public_path.join("app.html")
    return head :not_found unless page.exist?

    response.headers["Cache-Control"] = "no-cache"
    send_file page, type: "text/html", disposition: "inline"
  end
end
