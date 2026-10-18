module Api
  module V1
    # Goals: parts of the savings fund set aside for something. Each change
    # returns the whole fund, since it changes how much is free.
    class SavingsGoalsController < ApplicationController
      rescue_from(SavingsMovement::InsufficientFunds) do |e|
        render_error(:unprocessable_content, "insufficient_funds", e.message)
      end

      # POST /api/v1/savings/goals { name, amount (set aside now, default 0), target_amount (optional) }
      def create
        current_household.savings_goals.new(goal_params).save_setting_aside!
        render_fund(status: :created)
      end

      # PATCH /api/v1/savings/goals/:id { name, amount, target_amount }
      # amount is what's set aside: raise it to put more aside, lower it to release money.
      def update
        goal = find_goal
        goal.assign_attributes(goal_params)
        goal.save_setting_aside!
        render_fund
      end

      # POST /api/v1/savings/goals/:id/move { direction: add|remove, amount }
      # Moves money from free savings into the goal (add) or back out of it (remove).
      # amount is always positive; the direction decides which way.
      def move
        direction = params[:direction].to_s
        unless %w[add remove].include?(direction)
          return render_error(:unprocessable_content, "invalid_direction", "Direction must be add or remove")
        end

        amount = positive_amount
        return render_error(:unprocessable_content, "invalid_amount", "Enter an amount greater than 0") unless amount

        find_goal.move!(direction == "add" ? amount : -amount)
        render_fund
      end

      # DELETE /api/v1/savings/goals/:id -> archives it; its money goes back to free savings
      def destroy
        find_goal.archive!
        render_fund
      end

      private

      def find_goal
        current_household.savings_goals.active.find(params[:id])
      end

      def goal_params
        permitted = params.permit(:name, :amount, :target_amount)
        permitted[:amount] = 0 if permitted.key?(:amount) && permitted[:amount].blank?
        permitted
      end

      def positive_amount
        amount = BigDecimal(params[:amount].to_s)
        amount if amount.positive?
      rescue ArgumentError
        nil
      end

      def render_fund(status: :ok)
        render json: SavingsFundSerializer.call(current_household), status: status
      end
    end
  end
end
