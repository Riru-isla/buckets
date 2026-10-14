module Api
  module V1
    class BucketAllocationsController < ApplicationController
      # PATCH /api/v1/months/:month_id/allocations/:id { amount }
      # Adjusts one bucket for one month only; the bucket's default is untouched.
      def update
        month = current_household.months.find(params[:month_id])
        allocation = month.bucket_allocations.find(params[:id])
        allocation.update!(amount: params.require(:amount))
        render json: { allocation: BucketAllocationSerializer.call(allocation), month: MonthSerializer.call(month) }
      end
    end
  end
end
