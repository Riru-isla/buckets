module Assistant
  module Prefill
    # Values for the Plan page's "Add bucket" form.
    class Bucket
      include Values

      PATH = "/plan"
      KINDS = %w[spending savings].freeze

      def initialize(household)
        @household = household
      end

      def values(name:, monthly_amount:, kind: "spending")
        name = name!(:name, name)
        if named(@household.buckets.active, name)
          raise Invalid, "There is already a bucket called \"#{name}\": the user can change its amount on the Plan page."
        end
        raise Invalid, "kind must be spending or savings." unless KINDS.include?(kind)

        { name: name.truncate(50, omission: ""), kind: kind,
          monthly_amount: amount!(:monthly_amount, monthly_amount) || raise(Invalid, "monthly_amount is needed.") }
      end

      def action(**)
        { type: "prefill", form: "bucket", path: PATH, values: values(**) }
      end
    end
  end
end
