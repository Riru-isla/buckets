# A logged call to an AI provider (see Llm::Client). Metadata only: no content.
class LlmCall < ApplicationRecord
  belongs_to :household, optional: true

  enum :status, { success: 0, error: 1 }, validate: true

  validates :task, :provider, :latency_ms, presence: true
  validates :error, length: { maximum: 255 }
end
