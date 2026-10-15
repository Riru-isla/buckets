# Household-owned records that are never hard-deleted (past months keep
# referencing them) and are shown in a user-defined order.
module Archivable
  extend ActiveSupport::Concern

  MAX_AMOUNT = 10_000_000_000 # decimal(12,2)

  included do
    belongs_to :household

    scope :active, -> { where(archived_at: nil) }
    scope :ordered, -> { order(:position, :id) }

    validates :name, presence: true, length: { maximum: 50 }
    validates :name, uniqueness: { scope: :household_id, case_sensitive: false, conditions: -> { active } },
                     unless: :archived?

    normalizes :name, with: ->(name) { name.squish }

    before_create :append_to_end
  end

  def archived?
    archived_at.present?
  end

  private

  def append_to_end
    self.position = (self.class.where(household_id: household_id).maximum(:position) || -1) + 1 if position.zero?
  end
end
