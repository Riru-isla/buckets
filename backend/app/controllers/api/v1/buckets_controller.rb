module Api
  module V1
    class BucketsController < ApplicationController
      # GET /api/v1/buckets[?include_archived=true]
      def index
        buckets = current_household.buckets.ordered
        buckets = buckets.active unless ActiveModel::Type::Boolean.new.cast(params[:include_archived])
        render json: { buckets: buckets.map { |b| BucketSerializer.call(b) } }
      end

      # GET /api/v1/buckets/:id
      def show
        render json: { bucket: BucketSerializer.call(find_bucket) }
      end

      # POST /api/v1/buckets { name, kind, monthly_amount, color (optional, auto-assigned) }
      # Also allocates it in the current open month.
      def create
        bucket = current_household.buckets.create!(bucket_params)
        render json: { bucket: BucketSerializer.call(bucket) }, status: :created
      end

      # PATCH /api/v1/buckets/:id { name, kind, monthly_amount, color, for_receipts, position, apply_to_current_month }
      # for_receipts: true makes this the bucket new receipts go to (instead of any other).
      # apply_to_current_month (default true): also update this month's allocation.
      def update
        bucket = find_active_bucket
        apply = params.fetch(:apply_to_current_month, true)
        bucket.update_with_current_month!(bucket_params.merge(params.permit(:position)),
                                          apply_to_current_month: ActiveModel::Type::Boolean.new.cast(apply))
        render json: { bucket: BucketSerializer.call(bucket) }
      end

      # DELETE /api/v1/buckets/:id -> archives (soft delete); history is kept.
      def destroy
        bucket = find_active_bucket
        bucket.archive!
        render json: { bucket: BucketSerializer.call(bucket) }
      end

      private

      def bucket_params
        params.permit(:name, :kind, :monthly_amount, :color, :for_receipts)
      end

      def find_bucket
        current_household.buckets.find(params[:id])
      end

      def find_active_bucket
        current_household.buckets.active.find(params[:id])
      end
    end
  end
end
