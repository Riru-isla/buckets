module Api
  module V1
    class TagsController < ApplicationController
      # GET /api/v1/tags -> names for autocomplete, most used first
      def index
        tags = current_household.tags.left_joins(:expense_tags).group(:id)
                                .order(Arel.sql("COUNT(expense_tags.id) DESC"), :name)
        render json: { tags: tags.pluck(:name) }
      end
    end
  end
end
