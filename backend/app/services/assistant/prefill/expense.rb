module Assistant
  module Prefill
    # Turns what a model read (e.g. from a receipt) into values for the app's
    # own "new expense" form. Nothing is saved: the user reviews and saves.
    #
    # Bucket, category and tags come from the last expense with the same
    # description when there is one (what the user chose before beats a guess),
    # otherwise from the names the model suggested, matched to the household's.
    class Expense
      class Invalid < StandardError; end

      def initialize(household)
        @household = household
      end

      # Returns { description:, amount:, spent_on:, bucket_id:, category_id:, tags:, note: } (only what's known).
      def call(description:, amount:, spent_on: nil, bucket: nil, category: nil, note: nil)
        description = description.to_s.squish
        raise Invalid, "description can't be empty." if description.empty?

        last = @household.expenses.last_like(description)
        {
          description: description.truncate(100, omission: ""), amount: money(amount), spent_on: date(spent_on),
          bucket_id: last&.bucket_id || find(bucket, @household.buckets.active)&.id,
          category_id: last&.category_id || find(category, @household.categories.active)&.id,
          tags: last&.tag_names.presence, note: note.to_s.squish.presence
        }.compact
      end

      private

      def money(value)
        number = BigDecimal(value.to_s.tr(",", "."))
        raise Invalid, "amount must be more than 0." unless number.positive?

        Money.format(number)
      rescue ArgumentError
        raise Invalid, "amount must be an amount like 15.25."
      end

      # A date in the past year, or nil (the form defaults to today).
      def date(value)
        return if value.blank?

        day = Date.iso8601(value.to_s)
        raise Invalid, "spent_on #{value} is in the future." if day > Date.current

        day.iso8601 if day > 1.year.ago.to_date
      rescue Date::Error
        raise Invalid, "spent_on must be a date like 2026-10-14."
      end

      # Unknown names are left out rather than refused: the user picks in the form.
      def find(name, scope)
        name.present? ? scope.find { it.name.casecmp?(name.to_s.squish) } : nil
      end
    end
  end
end
