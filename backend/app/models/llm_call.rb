# A logged call to an AI provider, reported by the llm_kit gem (see
# config/initializers/llm_kit.rb). Metadata only: no question, answer or photo.
class LlmCall < ApplicationRecord
  belongs_to :household, optional: true

  enum :status, { success: 0, error: 1 }, validate: true

  validates :task, :provider, :latency_ms, presence: true
  validates :error, length: { maximum: 255 }

  # llm_kit's on_call hook. The household is the one passed to LlmKit::Client as context:.
  def self.record(call)
    create!(household: call[:context], **call.except(:context))
  end
end
