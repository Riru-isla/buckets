class ApplicationController < ActionController::API
  include Authentication
  include ErrorRendering
end
