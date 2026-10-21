# Deletes receipts rejected more than Receipt::REJECTED_KEPT_FOR ago, with their
# photos. Runs daily (config/recurring.yml).
class PurgeRejectedReceiptsJob < ApplicationJob
  queue_as :default

  def perform
    Receipt.expired_rejections.find_each(&:destroy!)
  end
end
