module Api
  module V1
    class TagsController < ApplicationController
      # GET /api/v1/tags -> [{ id, name, expenses_count }], most used first
      def index
        tags = current_household.tags.left_joins(:expense_tags).group(:id)
                                .select("tags.*, COUNT(expense_tags.id) AS expenses_count")
                                .order(Arel.sql("COUNT(expense_tags.id) DESC"), :name)
        render json: { tags: tags.map { |tag| serialize(tag, tag.expenses_count) } }
      end

      # POST /api/v1/tags { name }
      def create
        tag = current_household.tags.create!(name: params.require(:name))
        render json: { tag: serialize(tag, 0) }, status: :created
      end

      # PATCH /api/v1/tags/:id { name } -> renames everywhere; merges into an
      # existing tag with that name (the merged tag is returned)
      def update
        tag = current_household.tags.find(params[:id]).rename!(params.require(:name))
        render json: { tag: serialize(tag, tag.expense_tags.count) }
      end

      # GET /api/v1/tags/:id/expenses -> every expense with the tag, all months, newest first
      def expenses
        expenses = current_household.tags.find(params[:id]).expenses
                                    .includes(:bucket, :category, :tags, :recurring_expense, :created_by, :purchase)
                                    .newest_first
        render json: { expenses: expenses.map { |e| ExpenseSerializer.call(e) } }
      end

      # DELETE /api/v1/tags/:id -> removed from every expense; the expenses stay
      def destroy
        current_household.tags.find(params[:id]).remove_everywhere!
        head :no_content
      end

      private

      def serialize(tag, expenses_count)
        { id: tag.id, name: tag.name, expenses_count: expenses_count }
      end
    end
  end
end
