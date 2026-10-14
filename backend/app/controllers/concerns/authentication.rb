# Bearer-JWT authentication. Every controller requires a signed-in user unless it
# opts out with `allow_unauthenticated_access`.
#
# All financial data must be loaded through `current_household` so it is always
# scoped to the signed-in user's household.
module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private

  attr_reader :current_user

  def current_household
    current_user&.household
  end

  def require_authentication
    token = request.authorization.to_s[/\ABearer (.+)\z/, 1]
    @current_user = User.find_by(id: Auth::AccessToken.decode(token)) if token
    render_error(:unauthorized, "unauthorized", "Missing or invalid access token") unless @current_user
  rescue Auth::AccessToken::InvalidToken
    render_error(:unauthorized, "unauthorized", "Missing or invalid access token")
  end

  def require_owner
    render_error(:forbidden, "forbidden", "Only the household owner can do this") unless current_user.owner?
  end
end
