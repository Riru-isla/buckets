module Api
  module V1
    # The household's savings fund: a stored balance plus the history that explains it.
    class SavingsController < ApplicationController
      HISTORY_LIMIT = 200

      rescue_from(SavingsMovement::InsufficientFunds) do |e|
        render_error(:unprocessable_content, "insufficient_funds", e.message)
      end

      # GET /api/v1/savings -> { balance, movements (newest first) }
      def show
        render_fund
      end

      # POST /api/v1/savings/movements { kind: deposit|withdrawal, amount, description, occurred_on }
      # amount is always positive; the kind decides the direction.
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
          occurred_on: params[:occurred_on].presence || Date.current, created_by: current_user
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
        movements = current_household.savings_movements.includes(:bucket, :created_by).newest_first.limit(HISTORY_LIMIT)
        render json: {
          balance: Money.format(current_household.reload.savings_balance),
          movements: movements.map { |m| SavingsMovementSerializer.call(m) }
        }, status: status
      end
    end
  end
end
