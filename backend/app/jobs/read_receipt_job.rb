# Reads a receipt photo in the background: the phone only waits for the upload.
class ReadReceiptJob < ApplicationJob
  queue_as :default

  # provider: a model to ask first (e.g. to read it again with Claude), or nil.
  def perform(receipt, provider = nil)
    Receipts::Read.call(receipt, provider: provider)
  end
end
