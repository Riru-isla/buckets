module Api
  module V1
    class MonthsController < ApplicationController
      # GET /api/v1/months
      def index
        months = current_household.months.newest_first
        render json: { months: months.map { |m| MonthSerializer.call(m, include_details: false) } }
      end

      # GET /api/v1/months/current
      def current
        render json: { month: MonthSerializer.call(current_household.current_month!) }
      end

      # GET /api/v1/months/:id
      def show
        render json: { month: MonthSerializer.call(find_month) }
      end

      rescue_from(::Months::Close::NotOpen) { |e| render_error(:unprocessable_content, "month_not_open", e.message) }
      rescue_from(::Months::Close::InvalidInstructions) { |e| render_error(:unprocessable_content, "invalid_close", e.message) }

      # POST /api/v1/months/:id/close  -> returns the newly opened month
      #   { paid_on: when the next month's paycheck arrived (the day it starts; default today),
      #     buckets: [{ bucket_id, action: carry_over|to_savings|none }],
      #     move_expected_expense_ids: [...],
      #     plan: { buckets: [{ bucket_id, amount }], incomes: [{ income_source_id, expected_amount }],
      #             new_incomes: [{ name, expected_amount }] } }
      def close
        next_month = ::Months::Close.call(find_month, **close_options)
        render json: { month: MonthSerializer.call(next_month), savings_balance: savings_balance }
      end

      # POST /api/v1/months/:id/close_preview  (same body as close)
      # Returns what the next month would look like; nothing is saved. Ids in
      # the preview are temporary: refer to buckets/income sources by their own ids.
      def close_preview
        preview = ::Months::Close.preview(find_month, **close_options) do |next_month|
          { month: MonthSerializer.call(next_month), savings_balance: savings_balance }
        end
        render json: preview
      end

      private

      def savings_balance
        Money.format(current_household.reload.savings_balance)
      end

      def find_month
        current_household.months.find(params[:id])
      end

      def close_options
        plan = params.fetch(:plan, {})
        {
          paid_on: params[:paid_on].presence,
          leftovers: list(params[:buckets], :bucket_id, :action),
          move_expected_expense_ids: Array(params[:move_expected_expense_ids]),
          plan: {
            buckets: list(plan[:buckets], :bucket_id, :amount),
            incomes: list(plan[:incomes], :income_source_id, :expected_amount),
            new_incomes: list(plan[:new_incomes], :name, :expected_amount)
          }
        }
      end

      def list(items, *keys)
        Array(items).map { |item| item.permit(*keys).to_h.symbolize_keys }
      end
    end
  end
end
