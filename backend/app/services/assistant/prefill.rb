module Assistant
  # Turning what the user said into values for the app's own forms. The user
  # reviews each form and saves it; nothing here saves anything.
  module Prefill
    # What the model sent doesn't make sense; the message says what to fix.
    class Invalid < StandardError; end

    # Shared checks for the form builders.
    module Values
      private

      # A positive amount as "1500.00", nil when not given.
      def amount!(key, value)
        return if value.nil? || value.to_s.strip.empty?

        number = BigDecimal(value.to_s.tr(",", "."))
        raise Invalid, "#{key} must be more than 0." unless number.positive?

        Money.format(number)
      rescue ArgumentError
        raise Invalid, "#{key} must be an amount like 1500 or 99.90."
      end

      def name!(key, value)
        value.to_s.squish.presence || raise(Invalid, "#{key} can't be empty.")
      end

      # The record whose name matches (ignoring case and spaces), or nil.
      def named(scope, name)
        name.present? ? scope.find { it.name.casecmp?(name.to_s.squish) } : nil
      end
    end
  end
end
