module Api
  module V1
    class MeController < ApplicationController
      # GET /api/v1/me
      def show
        render json: { user: UserSerializer.call(current_user) }
      end

      # PATCH /api/v1/me { display_name, currency_symbol }
      def update
        current_user.update!(params.permit(:display_name, :currency_symbol))
        render json: { user: UserSerializer.call(current_user) }
      end
    end
  end
end
