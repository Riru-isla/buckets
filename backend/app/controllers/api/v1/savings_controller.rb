module Api
  module V1
    # The household's savings fund: a stored balance, the goals part of it is set
    # aside for, and the history that explains it.
    class SavingsController < ApplicationController
      rescue_from(SavingsMovement::InsufficientFunds) do |e|
        render_error(:unprocessable_content, "insufficient_funds", e.message)
      end

      # GET /api/v1/savings -> { balance, set_aside, free, goals, movements (newest first) }
      def show
        render_fund
      end

      # POST /api/v1/savings/movements { kind: deposit|withdrawal, amount, description, occurred_on, savings_goal_id }
      # amount is always positive; the kind decides the direction. With a goal, the
      # money goes into it or comes out of it; without one, it's free savings.
      def create_movement
        kind = params.require(:kind)
        unless %w[deposit withdrawal].include?(kind)
          return render_error(:unprocessable_content, "invalid_kind", "Kind must be deposit or withdrawal")
        end

        amount = positive_amount
        return render_error(:unprocessable_content, "invalid_amount", "Enter an amount greater than 0") unless amount

        SavingsMovement.record!(
          household: current_household, kind: kind, amount: kind == "withdrawal" ? -amount : amount,
          description: params[:description].presence || kind.humanize,
          occurred_on: params[:occurred_on].presence || Date.current, created_by: current_user,
          savings_goal: current_household.savings_goal_for(params[:savings_goal_id])
        )
        render_fund(status: :created)
      end

      private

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
