module Api
  module V1
    class IncomeSourcesController < ApplicationController
      # GET /api/v1/income_sources[?include_archived=true]
      def index
        sources = current_household.income_sources.ordered
        sources = sources.active unless ActiveModel::Type::Boolean.new.cast(params[:include_archived])
        render json: { income_sources: sources.map { |s| IncomeSourceSerializer.call(s) } }
      end

      # GET /api/v1/income_sources/:id
      def show
        render json: { income_source: IncomeSourceSerializer.call(current_household.income_sources.find(params[:id])) }
      end

      # POST /api/v1/income_sources { name, expected_amount }
      # Also adds it to the current open month.
      def create
        source = current_household.income_sources.create!(source_params)
        render json: { income_source: IncomeSourceSerializer.call(source) }, status: :created
      end

      # PATCH /api/v1/income_sources/:id { name, expected_amount, position, apply_to_current_month }
      # apply_to_current_month (default true): also update this month's expected amount.
      def update
        source = find_active_source
        apply = ActiveModel::Type::Boolean.new.cast(params.fetch(:apply_to_current_month, true))
        source.update_with_current_month!(source_params.merge(params.permit(:position)), apply_to_current_month: apply)
        render json: { income_source: IncomeSourceSerializer.call(source) }
      end

      # DELETE /api/v1/income_sources/:id -> archives (soft delete); history is kept.
      def destroy
        source = find_active_source
        source.archive!
        render json: { income_source: IncomeSourceSerializer.call(source) }
      end

      private

      def source_params
        params.permit(:name, :expected_amount)
      end

      def find_active_source
        current_household.income_sources.active.find(params[:id])
      end
    end
  end
end
