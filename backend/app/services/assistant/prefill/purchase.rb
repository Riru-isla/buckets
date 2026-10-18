module Assistant
  module Prefill
    # Turns what the user told the assistant about a purchase into values for
    # the app's own "new purchase" form. Nothing is saved: the user reviews the
    # form and clicks Save. Names are matched to the household's buckets,
    # categories and goals, so the form never gets an id that doesn't exist.
    class Purchase
      PATH = "/purchases/new"
      SOURCES = { "free_savings" => "savings", "elsewhere" => "other" }.freeze
      # What the model is told after filling the form in.
      NOTE = "The new purchase form will open with these values for the user to check. Nothing is saved: " \
             "tell the user to review the form and click \"Add purchase\"."

      class Invalid < StandardError; end

      def initialize(household)
        @household = household
      end

      # Returns the action for the app ({ type: "prefill", form:, path:, values: })
      # or raises Invalid with what to fix.
      def call(name:, total_amount:, how: nil, upfront_amount: nil, upfront_from: nil, goal: nil,
               monthly_amount: nil, bucket: nil, category: nil, first_payment: nil, note: nil)
        raise Invalid, "name can't be empty." if name.blank?

        monthly = amount(:monthly_amount, monthly_amount)
        how ||= monthly ? "parts" : "outright"
        values = {
          name: name.squish, total_amount: amount(:total_amount, total_amount), how: how,
          category_id: find(:category, category, @household.categories.active)&.id,
          note: note&.squish.presence
        }
        values.merge!(how == "outright" ? outright(upfront_from, goal) : in_parts(how, monthly, upfront_amount, upfront_from, goal))
        values[:bucket_id] = find(:bucket, bucket, @household.buckets.active)&.id if how != "outright"
        values[:first_payment] = first_payment if first_payment && how != "outright"
        { type: "prefill", form: "purchase", path: PATH, values: values.compact }
      end

      private

      def outright(upfront_from, goal)
        raise Invalid, "Paying outright comes from savings: use upfront_from free_savings or goal." if upfront_from == "elsewhere"

        { upfront_source: source(upfront_from || "free_savings", goal) }
      end

      def in_parts(how, monthly, upfront_amount, upfront_from, goal)
        raise Invalid, "monthly_amount is needed when paying in parts." unless monthly

        upfront = amount(:upfront_amount, upfront_amount)
        values = { monthly_amount: monthly, upfront_amount: upfront }
        # Already paying it off: what was paid before Buckets has no source to pick.
        values[:upfront_source] = source(upfront_from || "free_savings", goal) if upfront && how == "parts"
        values
      end

      def source(from, goal_name)
        return SOURCES.fetch(from) unless from == "goal"
        raise Invalid, "Say which goal with the goal parameter." if goal_name.blank?

        "goal:#{find(:goal, goal_name, @household.savings_goals.active).id}"
      end

      # Positive amount as "1500.00", or nil when not given.
      def amount(key, value)
        return if value.nil?

        number = BigDecimal(value.to_s.tr(",", "."))
        raise Invalid, "#{key} must be more than 0." unless number.positive?

        Money.format(number)
      rescue ArgumentError
        raise Invalid, "#{key} must be an amount like 1500 or 99.90."
      end

      def find(kind, name, scope)
        return if name.blank?

        scope.find { it.name.casecmp?(name.squish) } ||
          raise(Invalid, "There is no #{kind} called \"#{name}\". #{kind.to_s.pluralize.capitalize}: #{scope.map(&:name).join(', ').presence || 'none'}.")
      end
    end
  end
end
