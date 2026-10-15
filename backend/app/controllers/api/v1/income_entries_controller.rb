module Api
  module V1
    class IncomeEntriesController < ApplicationController
      # PATCH /api/v1/months/:month_id/income_entries/:id { real_amount, expected_amount }
      # real_amount: what actually arrived (null clears it).
      # expected_amount: adjusts this month only; the source's default is untouched.
      def update
        month = current_household.months.find(params[:month_id])
        entry = month.income_entries.find(params[:id])
        entry.update!(params.permit(:real_amount, :expected_amount))
        render json: { income_entry: IncomeEntrySerializer.call(entry), month: MonthSerializer.call(month) }
      end
    end
  end
end
