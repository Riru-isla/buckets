module Api
  module V1
    class ExpensesController < ApplicationController
      EDITABLE = %i[bucket_id category_id description amount status spent_on note purchase_id].freeze

      # GET /api/v1/expenses[?month_id=&bucket_id=&category_id=&status=&tag=]
      # Defaults to the current open month, newest first (expected ones on top).
      def index
        month = params[:month_id] ? current_household.months.find(params[:month_id]) : current_household.current_month!
        expenses = month.expenses.includes(:bucket, :category, :tags, :recurring_expense, :created_by).newest_first
        expenses = expenses.where(params.permit(:bucket_id, :category_id, :status).to_h)
        expenses = expenses.where(id: ExpenseTag.joins(:tag).where(tags: { name: Tag.normalize(params[:tag]) })
                                                .select(:expense_id)) if params[:tag].present?
        render json: { month_id: month.id, expenses: expenses.map { |e| ExpenseSerializer.call(e) } }
      end

      # GET /api/v1/expenses/:id
      def show
        render json: { expense: ExpenseSerializer.call(find_expense) }
      end

      # POST /api/v1/expenses
      #   { bucket_id, category_id, description, amount, status (confirmed|expected),
      #     spent_on, note, tags: [...], repeats_monthly, receipt_id }
      # receipt_id: accepts that receipt (to review or failed) with this expense.
      # Always goes into the current open month; spent_on defaults to today.
      def create
        expense = ::Expenses::Create.call(
          household: current_household, user: current_user, attributes: expense_params,
          repeats_monthly: ActiveModel::Type::Boolean.new.cast(params[:repeats_monthly]),
          receipt: receipt_to_accept
        )
        render json: { expense: ExpenseSerializer.call(expense) }, status: :created
      end

      # PATCH /api/v1/expenses/:id { any editable field, tags, repeats_monthly }
      # repeats_monthly: true starts repeating from this expense, false stops it.
      def update
        expense = find_expense
        Expense.transaction do
          expense.update!(expense_params)
          expense.update_repeating!(ActiveModel::Type::Boolean.new.cast(params[:repeats_monthly])) if params.key?(:repeats_monthly)
        end
        render json: { expense: ExpenseSerializer.call(expense) }
      end

      # POST /api/v1/expenses/:id/confirm { amount, spent_on }  -> marks an expected expense as paid
      def confirm
        expense = find_expense
        expense.confirm!(amount: params[:amount], spent_on: params[:spent_on])
        render json: { expense: ExpenseSerializer.call(expense) }
      end

      # DELETE /api/v1/expenses/:id
      def destroy
        expense = find_expense
        return render_validation_errors(expense) unless expense.destroy

        head :no_content
      end

      # GET /api/v1/expenses/suggestion?description=Mercadona
      # Bucket, category and tags used last time for the same description.
      def suggestion
        last = current_household.expenses.last_like(params[:description])
        suggestion = last && { bucket_id: last.bucket_id, category_id: last.category_id, tags: last.tag_names }
        render json: { suggestion: suggestion }
      end

      private

      # receipt_id: the receipt this expense comes from, accepted with it.
      def receipt_to_accept
        return if params[:receipt_id].blank?

        receipt = current_household.receipts.find(params[:receipt_id])
        raise ActiveRecord::RecordNotFound unless receipt.to_review? || receipt.failed?

        receipt
      end

      def expense_params
        permitted = params.permit(*EDITABLE)
        permitted[:tag_names] = params[:tags] if params.key?(:tags)
        permitted
      end

      def find_expense
        current_household.expenses.find(params[:id])
      end
    end
  end
end
