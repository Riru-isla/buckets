module Api
  module V1
    class HealthController < ApplicationController
      allow_unauthenticated_access
      def show
        render json: { status: "ok", app: "buckets", api_version: "v1" }
      end
    end
  end
end
