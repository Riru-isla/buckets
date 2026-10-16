# Accepts tag names (`tag_names = ["warhammer"]`) and stores them as household tags on save.
module Taggable
  extend ActiveSupport::Concern

  included do
    has_many :expense_tags, dependent: :delete_all
    has_many :tags, -> { order(:name) }, through: :expense_tags

    validate :tag_names_within_limits
    before_save :apply_tag_names
  end

  # Always sorted so API output is stable.
  def tag_names
    (@pending_tag_names || tags.map(&:name)).sort
  end

  def tag_names=(names)
    @pending_tag_names = Tag.normalize_list(names)
  end

  private

  def tag_names_within_limits
    return if @pending_tag_names.nil?

    errors.add(:tag_names, "can have at most #{Tag::MAX_PER_EXPENSE} tags") if @pending_tag_names.size > Tag::MAX_PER_EXPENSE
    if @pending_tag_names.any? { it.length > Tag::MAX_LENGTH }
      errors.add(:tag_names, "must each be at most #{Tag::MAX_LENGTH} characters")
    end
  end

  def apply_tag_names
    return if @pending_tag_names.nil?

    self.tags = @pending_tag_names.map { |name| household.tags.find_or_create_by!(name: name) }
    @pending_tag_names = nil
  end
end
