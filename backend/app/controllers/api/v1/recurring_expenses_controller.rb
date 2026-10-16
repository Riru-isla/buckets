module Api
  module V1
    class RecurringExpensesController < ApplicationController
      # GET /api/v1/recurring_expenses -> active ones
      def index
        recurring = current_household.recurring_expenses.active.includes(:bucket, :category).order(:description)
        render json: { recurring_expenses: recurring.map { |r| RecurringExpenseSerializer.call(r) } }
      end

      # PATCH /api/v1/recurring_expenses/:id { description, amount, bucket_id, category_id, tags }
      # Affects future months only.
      def update
        recurring = find_active
        attributes = params.permit(:description, :amount, :bucket_id, :category_id)
        attributes[:tag_names] = params[:tags] if params.key?(:tags)
        recurring.update!(attributes)
        render json: { recurring_expense: RecurringExpenseSerializer.call(recurring) }
      end

      # DELETE /api/v1/recurring_expenses/:id -> stops repeating; past expenses are kept.
      def destroy
        recurring = find_active
        recurring.stop!
        render json: { recurring_expense: RecurringExpenseSerializer.call(recurring) }
      end

      private

      def find_active
        current_household.recurring_expenses.active.find(params[:id])
      end
    end
  end
end
