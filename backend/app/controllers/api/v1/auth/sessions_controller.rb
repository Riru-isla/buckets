module Api
  module V1
    module Auth
      class SessionsController < ApplicationController
        allow_unauthenticated_access only: %i[create refresh]
        rate_limit to: 10, within: 3.minutes, only: :create,
                   with: -> { render_error(:too_many_requests, "rate_limited", "Too many attempts, try again later") }

        # POST /api/v1/auth/login { email, password }
        def create
          user = User.authenticate_by(email: params[:email].to_s, password: params[:password].to_s)
          return render_error(:unauthorized, "invalid_credentials", "Invalid email or password") unless user

          render json: { user: UserSerializer.call(user), **::Auth::TokenPair.issue(user) }
        end

        # POST /api/v1/auth/refresh { refresh_token }
        # Rotates: the used refresh token is revoked and a new pair is issued.
        def refresh
          token = RefreshToken.find_active(params[:refresh_token])
          return render_error(:unauthorized, "invalid_refresh_token", "Refresh token is invalid or expired") unless token

          token.revoke!
          render json: ::Auth::TokenPair.issue(token.user)
        end

        # DELETE /api/v1/auth/logout { refresh_token }
        # Revokes the given refresh token (this device). The access JWT simply expires.
        def destroy
          RefreshToken.find_active(params[:refresh_token])&.then do |token|
            token.revoke! if token.user_id == current_user.id
          end
          head :no_content
        end
      end
    end
  end
end
