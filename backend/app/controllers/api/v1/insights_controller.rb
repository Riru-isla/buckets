module Api
  module V1
    class InsightsController < ApplicationController
      # GET /api/v1/insights[?month_id=] -> the report for a month (default: the open one)
      def show
        month = params[:month_id] ? current_household.months.find(params[:month_id]) : current_household.current_month!
        render json: { insights: ::Insights::Report.call(month) }
      end
    end
  end
end
