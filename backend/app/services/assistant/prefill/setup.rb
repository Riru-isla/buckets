module Assistant
  module Prefill
    # A guided setup: the steps to create income, buckets and repeating expenses
    # one by one, each in its own form that the user checks and saves (or skips).
    # The app walks through them; the model is asked only once.
    #
    # Order matters: buckets come before the expenses paid from them. Expense
    # steps name their bucket and category, matched when the step opens, since
    # a bucket may only exist after an earlier step. What already exists in the
    # app is left out.
    class Setup
      include Values

      MAX_STEPS = 40

      def initialize(household)
        @household = household
      end

      # items: arrays of { "name"/"description", "amount", ... } as the tool received them.
      # Returns { type: "setup", steps: [...], skipped: [...] }.
      def action(income_sources: [], buckets: [], repeating_expenses: [])
        @skipped = []
        steps = income_steps(income_sources) + bucket_steps(buckets)
        steps += expense_steps(repeating_expenses, buckets)
        raise Invalid, "Nothing to set up: everything is already in the app, or the plan was empty." if steps.empty?
        raise Invalid, "That's more than #{MAX_STEPS} steps; set up the main things first." if steps.size > MAX_STEPS

        { type: "setup", steps: steps, skipped: @skipped }
      end

      private

      def income_steps(items)
        items.filter_map do |item|
          name = name!(:name, item["name"])
          next skip("income #{name}") if named(@household.income_sources.active, name)

          step("income_source", IncomeSource::PATH, "Income: #{name}",
               name: name.truncate(50, omission: ""), expected_amount: required_amount(item, name))
        end
      end

      def bucket_steps(items)
        items.filter_map do |item|
          name = name!(:name, item["name"])
          next skip("bucket #{name}") if named(@household.buckets.active, name)

          kind = item["kind"].presence || "spending"
          raise Invalid, "#{name}: kind must be spending or savings." unless Bucket::KINDS.include?(kind)

          step("bucket", Bucket::PATH, "Bucket: #{name}",
               name: name.truncate(50, omission: ""), monthly_amount: required_amount(item, name), kind: kind)
        end
      end

      def expense_steps(items, planned_buckets)
        planned = planned_buckets.map { it["name"].to_s.squish }
        items.filter_map do |item|
          description = name!(:description, item["description"])
          next skip("repeating expense #{description}") if repeating?(description)

          bucket = bucket_name(item["bucket"], planned, description)
          category = named(@household.categories.active, item["category"])&.name
          step("expense", Expense::PATH, "Repeating expense: #{description}",
               description: description.truncate(100, omission: ""), amount: required_amount(item, description),
               bucket_name: bucket, category_name: category, paid: false, repeats_monthly: true)
        end
      end

      # A bucket in the app or in this plan (its exact name, as the form will show it).
      def bucket_name(name, planned, description)
        return if name.blank?

        named(@household.buckets.active, name)&.name || planned.find { it.casecmp?(name.to_s.squish) } ||
          raise(Invalid, "#{description} is paid from \"#{name}\", which is neither a bucket in the app nor in this plan.")
      end

      def repeating?(description)
        @household.recurring_expenses.active.any? { it.description.casecmp?(description) }
      end

      def required_amount(item, label)
        amount!("#{label}: amount", item["amount"]) || raise(Invalid, "#{label}: amount is needed.")
      end

      def step(form, path, title, **values)
        { form: form, path: path, title: title, values: values.compact }
      end

      def skip(what)
        @skipped << "#{what} (already in the app)"
        nil
      end
    end
  end
end
