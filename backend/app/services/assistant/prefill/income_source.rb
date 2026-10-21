module Assistant
  module Prefill
    # Values for the Plan page's "Add income" form.
    class IncomeSource
      include Values

      PATH = "/plan"

      def initialize(household)
        @household = household
      end

      def values(name:, expected_amount:)
        name = name!(:name, name)
        if named(@household.income_sources.active, name)
          raise Invalid, "There is already an income called \"#{name}\": the user can change its amount on the Plan page."
        end

        { name: name.truncate(50, omission: ""), expected_amount: amount!(:expected_amount, expected_amount) ||
                                                              raise(Invalid, "expected_amount is needed.") }
      end

      def action(**)
        { type: "prefill", form: "income_source", path: PATH, values: values(**) }
      end
    end
  end
end
