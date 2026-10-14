module Api
  module V1
    class HouseholdsController < ApplicationController
      before_action :require_owner, only: %i[update regenerate_invite_code]

      # GET /api/v1/household
      def show
        render json: { household: HouseholdSerializer.call(current_household, viewer: current_user) }
      end

      # PATCH /api/v1/household { name }   (owner only)
      def update
        current_household.update!(params.permit(:name))
        show
      end

      # POST /api/v1/household/invite_code   (owner only) — old code stops working
      def regenerate_invite_code
        current_household.regenerate_invite_code!
        show
      end
    end
  end
end
