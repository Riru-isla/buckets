module Api
  module V1
    module Auth
      # POST /api/v1/auth/register
      #   { email, password, display_name, household_name }  -> creates a new household (owner)
      #   { email, password, display_name, invite_code }     -> joins an existing household (member)
      class RegistrationsController < ApplicationController
        allow_unauthenticated_access
        rate_limit to: 10, within: 3.minutes, only: :create,
                   with: -> { render_rate_limited }

        def create
          user = User.new(params.permit(:email, :password, :display_name))

          if params[:invite_code].present?
            household = Household.find_by(invite_code: Household.normalize_invite_code(params[:invite_code]))
            return render_error(:unprocessable_content, "invalid_invite_code", "Invite code not found") unless household
          elsif !new_households_allowed?
            return render_error(:forbidden, "registration_closed",
                                "New accounts need an invite code from an existing household")
          end

          ActiveRecord::Base.transaction do
            if household
              user.household = household
              user.role = :member
            else
              user.household = Household.create!(name: params[:household_name].presence || default_household_name)
              user.role = :owner
            end
            user.save!
          end

          render json: { user: UserSerializer.call(user), **::Auth::TokenPair.issue(user) }, status: :created
        end

        private

        # ALLOW_NEW_HOUSEHOLDS=false: once your household exists, a public address
        # (e.g. through ngrok) can't be used to create new ones; invite codes still work.
        def new_households_allowed?
          ENV.fetch("ALLOW_NEW_HOUSEHOLDS", "true") != "false"
        end

        def default_household_name
          "#{params[:display_name].presence || 'My'}'s household"
        end
      end
    end
  end
end
