module Api
  module V1
    class MonthsController < ApplicationController
      # GET /api/v1/months
      def index
        months = current_household.months.newest_first
        render json: { months: months.map { |m| MonthSerializer.call(m, include_allocations: false) } }
      end

      # GET /api/v1/months/current
      def current
        render json: { month: MonthSerializer.call(current_household.current_month!) }
      end

      # GET /api/v1/months/:id
      def show
        render json: { month: MonthSerializer.call(find_month) }
      end

      # POST /api/v1/months/:id/close  -> returns the newly opened month
      def close
        next_month = ::Months::Close.call(find_month)
        render json: { month: MonthSerializer.call(next_month) }
      rescue ::Months::Close::NotOpen => e
        render_error(:unprocessable_content, "month_not_open", e.message)
      end

      private

      def find_month
        current_household.months.find(params[:id])
      end
    end
  end
end
