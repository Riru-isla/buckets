module Assistant
  module Prefill
    # Turns what a model read or was told into values for the app's own "new
    # expense" form. Nothing is saved: the user reviews and saves.
    #
    # Bucket and category: from a receipt, the last expense with the same
    # description wins (what the user chose before beats a guess); from the
    # chat, what the user said wins (prefer_history: false). Tags come from that
    # last expense either way.
    class Expense
      include Values

      Invalid = Prefill::Invalid
      PATH = "/expenses/new"

      def initialize(household)
        @household = household
      end

      # Returns { description:, amount:, spent_on:, bucket_id:, category_id:, tags:, note:, paid:,
      # repeats_monthly: } (only what's known).
      def call(description:, amount:, spent_on: nil, bucket: nil, category: nil, note: nil,
               paid: nil, repeats_monthly: nil, prefer_history: true)
        description = description.to_s.squish
        raise Invalid, "description can't be empty." if description.empty?

        last = @household.expenses.last_like(description)
        said_bucket = named(@household.buckets.active, bucket)&.id
        said_category = named(@household.categories.active, category)&.id
        {
          description: description.truncate(100, omission: ""), amount: money(amount), spent_on: date(spent_on),
          bucket_id: prefer_history ? last&.bucket_id || said_bucket : said_bucket || last&.bucket_id,
          category_id: prefer_history ? last&.category_id || said_category : said_category || last&.category_id,
          tags: last&.tag_names.presence, note: note.to_s.squish.presence,
          paid: paid, repeats_monthly: repeats_monthly
        }.compact
      end

      # The chat's version: an action that opens the new expense form filled in.
      # A repeating expense starts as expected (not paid yet) unless told otherwise.
      def action(paid: nil, repeats_monthly: false, **)
        paid = !repeats_monthly if paid.nil?
        values = call(**, paid: paid, repeats_monthly: repeats_monthly, prefer_history: false)
        { type: "prefill", form: "expense", path: PATH, values: values }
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
    end
  end
end
