module Api
  module V1
    class CategoriesController < ApplicationController
      # GET /api/v1/categories[?include_archived=true]
      def index
        categories = current_household.categories.ordered
        categories = categories.active unless ActiveModel::Type::Boolean.new.cast(params[:include_archived])
        render json: { categories: categories.map { |c| CategorySerializer.call(c) } }
      end

      # POST /api/v1/categories { name }
      def create
        category = current_household.categories.create!(params.permit(:name))
        render json: { category: CategorySerializer.call(category) }, status: :created
      end

      # PATCH /api/v1/categories/:id { name, position }
      def update
        category = find_active_category
        category.update!(params.permit(:name, :position))
        render json: { category: CategorySerializer.call(category) }
      end

      # DELETE /api/v1/categories/:id -> archives; existing expenses keep it.
      def destroy
        category = find_active_category
        category.archive!
        render json: { category: CategorySerializer.call(category) }
      end

      private

      def find_active_category
        current_household.categories.active.find(params[:id])
      end
    end
  end
end
