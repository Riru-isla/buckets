module Assistant
  # The only things the AI can do: read this household's data, and fill in the
  # app's forms for the user to review (the user always saves; the AI never does).
  #
  # Guardrails, all enforced here rather than trusted to the model:
  # - allowlist: only the tools defined below can run; anything else is an error
  # - validated input: unknown keys, wrong types and bad values are rejected
  # - scoped: every query goes through the household; other ids are "not found"
  # - read-only: no tool writes anything; prefill tools only return form values,
  #   which the app shows in its own form for the user to check and save
  # - bounded: results are capped in size
  class Tools
    MAX_RESULT_CHARS = 30_000
    MAX_EXPENSES = 150

    DEFINITIONS = [
      {
        name: "list_months",
        description: "List the household's months, newest first, with their id and whether they are open or closed. " \
                     "Use it to find the id of a month before asking for its details.",
        input_schema: { type: "object", properties: {}, required: [], additionalProperties: false }
      },
      {
        name: "get_month",
        description: "Where a month stands (default: the open month), like the app's main screen: income expected " \
                     "and received, and for each bucket the amount (including what was carried over), spent (paid), " \
                     "expected (not paid yet), remaining (amount - spent) and free (remaining - expected; negative " \
                     "means over budget). Use it for \"how much is left\" questions.",
        input_schema: {
          type: "object",
          properties: { month_id: { type: "integer", description: "A month id from list_months." } },
          required: [], additionalProperties: false
        }
      },
      {
        name: "get_insights",
        description: "Spending report for one month compared with the previous month and the usual (average of the " \
                     "3 months before): totals, each bucket, each category with a 6-month trend, the biggest changes " \
                     "and the expenses explaining them, tags, and income/spent/saved per month. Only paid expenses " \
                     "count. change_vs_previous / change_vs_average are already worked out (positive = spent more). " \
                     "It compares only with the month before: for older months, call it again with their month_id. " \
                     "Without month_id it reports on the open month (marked so_far).",
        input_schema: {
          type: "object",
          properties: { month_id: { type: "integer", description: "A month id from list_months." } },
          required: [], additionalProperties: false
        }
      },
      {
        name: "list_expenses",
        description: "List the expenses of one month (default: the open month), newest first, with bucket, category, " \
                     "tags, amount, date and whether they are paid or still expected. Filter by bucket, category, " \
                     "tag or status to answer detailed questions. At most #{MAX_EXPENSES} are returned.",
        input_schema: {
          type: "object",
          properties: {
            month_id: { type: "integer", description: "A month id from list_months." },
            bucket_id: { type: "integer", description: "A bucket id from get_overview." },
            category_id: { type: "integer", description: "A category id from get_overview." },
            tag: { type: "string", description: "A tag name, without #." },
            status: { type: "string", enum: %w[confirmed expected], description: "confirmed = paid, expected = not paid yet." }
          },
          required: [], additionalProperties: false
        }
      },
      {
        name: "get_overview",
        description: "How the household is set up: buckets (with ids and monthly amounts), income sources, " \
                     "categories (with ids), tags, repeating monthly expenses, and the savings fund balance.",
        input_schema: { type: "object", properties: {}, required: [], additionalProperties: false }
      },
      {
        name: "get_savings",
        description: "The savings fund: balance, how much is free and how much is set aside in goals (things the " \
                     "user is saving for, with an optional target), and the latest movements (leftovers added at " \
                     "month close, overspending covered, deposits, withdrawals, purchase payments; with the goal " \
                     "they came from or went to, if any).",
        input_schema: { type: "object", properties: {}, required: [], additionalProperties: false }
      },
      {
        name: "prefill_purchase_form",
        description: "Opens the app's \"new purchase\" form filled in with these values, for the user to check " \
                     "and save themselves (nothing is saved by this tool). Use it when the user wants to add a " \
                     "purchase: something bought outright from savings, or paid in parts (an optional upfront " \
                     "payment plus a monthly payment from a bucket). Leave out what the user didn't say; the form " \
                     "has defaults. Bucket, category and goal are names from get_overview / get_savings.",
        input_schema: {
          type: "object",
          properties: {
            name: { type: "string", description: "What is bought, e.g. \"Xbox\"." },
            total_amount: { type: "number", description: "Everything it costs in total, e.g. 1500." },
            how: { type: "string", enum: %w[outright parts existing],
                   description: "outright: all at once from savings; parts: monthly payments (optionally with an " \
                                "upfront payment); existing: already being paid off before using Buckets." },
            upfront_amount: { type: "number", description: "Paid at the start (parts) or already paid (existing)." },
            upfront_from: { type: "string", enum: %w[free_savings goal elsewhere],
                            description: "Where the upfront (or outright) money comes from. Default free_savings." },
            goal: { type: "string", description: "The savings goal's name, when upfront_from is goal." },
            monthly_amount: { type: "number", description: "Monthly payment (parts and existing)." },
            bucket: { type: "string", description: "Bucket name the monthly payment comes from." },
            category: { type: "string", description: "Category name, e.g. Shopping." },
            first_payment: { type: "string", enum: %w[this_month next_month],
                             description: "When the first monthly payment is due. Default next_month." },
            note: { type: "string", description: "Optional note." }
          },
          required: %w[name total_amount], additionalProperties: false
        }
      },
      {
        name: "prefill_expense_form",
        description: "Opens the app's \"new expense\" form filled in, for the user to check and save (nothing is " \
                     "saved by this tool). For a one-off expense, or a repeating one (repeats_monthly: rent, " \
                     "subscriptions, the gym...): repeating ones come back as expected every month. Bucket and " \
                     "category are names from get_overview.",
        input_schema: {
          type: "object",
          properties: {
            description: { type: "string", description: "What it is, short: \"Rent\", \"Netflix\", \"Mercadona\"." },
            amount: { type: "number", description: "The amount, e.g. 650." },
            bucket: { type: "string", description: "The bucket it's paid from." },
            category: { type: "string", description: "A category name." },
            repeats_monthly: { type: "boolean", description: "true for something paid every month." },
            paid: { type: "boolean", description: "Already paid this month? Default: yes for one-off, no for repeating." },
            note: { type: "string", description: "Optional note." }
          },
          required: %w[description amount], additionalProperties: false
        }
      },
      {
        name: "prefill_income_form",
        description: "Opens the Plan page's \"Add income\" form filled in, for the user to check and save: a new " \
                     "source of income expected every month (a salary, a pension...).",
        input_schema: {
          type: "object",
          properties: {
            name: { type: "string", description: "e.g. \"Salary\"." },
            expected_amount: { type: "number", description: "What is expected each month." }
          },
          required: %w[name expected_amount], additionalProperties: false
        }
      },
      {
        name: "prefill_bucket_form",
        description: "Opens the Plan page's \"Add bucket\" form filled in, for the user to check and save: a new " \
                     "part of the monthly income set apart for something (\"Day to day\", \"Holidays\").",
        input_schema: {
          type: "object",
          properties: {
            name: { type: "string", description: "The bucket's name." },
            monthly_amount: { type: "number", description: "How much goes into it each month." },
            kind: { type: "string", enum: %w[spending savings], description: "savings: money kept, not spent. Default spending." }
          },
          required: %w[name monthly_amount], additionalProperties: false
        }
      },
      {
        name: "plan_setup",
        description: "Guided setup, when the user asks for help setting up the app (or a big part of it) from what " \
                     "they tell you: their income, how they want to split it into buckets, and their repeating " \
                     "expenses. The app then opens each form in turn for the user to check and save, one by one " \
                     "(they can skip any). Only include what the user said; what already exists is left out.",
        input_schema: {
          type: "object",
          properties: {
            income_sources: { type: "array", items: { type: "object", properties: {
              name: { type: "string" }, amount: { type: "number", description: "Expected each month." }
            }, required: %w[name amount], additionalProperties: false } },
            buckets: { type: "array", items: { type: "object", properties: {
              name: { type: "string" }, amount: { type: "number", description: "Each month." },
              kind: { type: "string", enum: %w[spending savings] }
            }, required: %w[name amount], additionalProperties: false } },
            repeating_expenses: { type: "array", items: { type: "object", properties: {
              description: { type: "string" }, amount: { type: "number" },
              bucket: { type: "string", description: "A bucket in the app or in this plan." },
              category: { type: "string" }
            }, required: %w[description amount], additionalProperties: false } }
          },
          required: [], additionalProperties: false
        }
      },
      {
        name: "list_purchases",
        description: "Big things paid outright or in parts: total, paid so far, what is left, monthly payment, " \
                     "the bucket paying it and when the last payment is expected.",
        input_schema: { type: "object", properties: {}, required: [], additionalProperties: false }
      }
    ].freeze

    def initialize(household)
      @household = household
    end

    def definitions
      DEFINITIONS
    end

    # Runs a tool the model asked for. Returns { content: "<json>", is_error: }.
    def call(name, input)
      @action = nil
      definition = DEFINITIONS.find { it[:name] == name }
      return error("Unknown tool \"#{name}\". Available: #{DEFINITIONS.map { it[:name] }.join(', ')}") unless definition

      arguments, problem = validate(definition[:input_schema], input)
      return error(problem) if problem

      data = send(name, **arguments)
      result({ ok: true, data: data }).merge(@action ? { action: @action } : {})
    rescue Prefill::Invalid => e
      error(e.message)
    rescue ActiveRecord::RecordNotFound
      error("Not found: no such id in this household. Leave month_id out for the open month, or use the ids " \
            "from list_months / get_overview. This error does not mean there is no data.")
    end

    private

    def list_months
      @household.months.newest_first.map do |month|
        { id: month.id, year: month.starts_on.year, month: month.starts_on.month, status: month.status }
      end
    end

    # The month as the app shows it, minus what only matters to the screen.
    def get_month(month_id: nil)
      month = MonthSerializer.call(find_month(month_id))
      month.merge(
        income_entries: month[:income_entries].map { it.slice(:income_source_name, :expected_amount, :real_amount) },
        allocations: month[:allocations].map do
          it.slice(:bucket_id, :bucket_name, :kind, :amount, :carried_over, :spent, :expected, :remaining, :free,
                   :leftover_amount, :leftover_action).compact
        end
      )
    end

    def get_insights(month_id: nil)
      report = Insights::Report.call(find_month(month_id))
      labels = report[:trend].map { format("%<year>d-%<month>02d", it) }
      spell_out(report, labels)
    end

    # Does the arithmetic and labelling models get wrong: signed differences
    # (positive = spent more) and which month each trend value belongs to.
    def spell_out(node, labels)
      case node
      when Array then node.map { spell_out(it, labels) }
      when Hash
        node = node.transform_values { spell_out(it, labels) }
        node[:trend] = labels.zip(node[:trend]).to_h if node[:trend]&.first.is_a?(String)
        node[:change_vs_previous] = signed_change(node[:spent], node[:previous_spent]) if node[:previous_spent]
        node[:change_vs_average] = signed_change(node[:spent], node[:average_spent]) if node[:average_spent]
        node
      else node
      end
    end

    def signed_change(amount, other)
      change = BigDecimal(amount) - BigDecimal(other)
      change.positive? ? "+#{Money.format(change)}" : Money.format(change)
    end

    def list_expenses(month_id: nil, bucket_id: nil, category_id: nil, tag: nil, status: nil)
      month = find_month(month_id)
      # Unknown ids are errors, not an empty list the model would read as "nothing spent".
      @household.buckets.find(bucket_id) if bucket_id
      @household.categories.find(category_id) if category_id
      matching = month.expenses.where({ bucket_id:, category_id:, status: }.compact)
      if tag
        matching = matching.where(id: ExpenseTag.joins(:tag).where(tags: { name: Tag.normalize(tag) }).select(:expense_id))
      end
      total = matching.count
      {
        month: { id: month.id, year: month.starts_on.year, month: month.starts_on.month, status: month.status },
        count: total,
        # Summed without preloading: with the tags joined in, an expense with two
        # tags would be counted twice.
        paid_total: Money.format(matching.confirmed.sum(:amount)),
        truncated: total > MAX_EXPENSES,
        expenses: matching.includes(:bucket, :category, :tags, :purchase).newest_first.limit(MAX_EXPENSES).map do |expense|
          {
            description: expense.description, amount: Money.format(expense.amount), status: expense.status,
            spent_on: expense.spent_on&.iso8601, bucket: expense.bucket.name, category: expense.category.name,
            tags: expense.tag_names, purchase: expense.purchase&.name
          }
        end
      }
    end

    def get_overview
      {
        buckets: @household.buckets.active.ordered.map do |bucket|
          { id: bucket.id, name: bucket.name, kind: bucket.kind, monthly_amount: Money.format(bucket.monthly_amount) }
        end,
        income_sources: @household.income_sources.active.ordered.map do |source|
          { name: source.name, expected_amount: Money.format(source.expected_amount) }
        end,
        categories: @household.categories.active.ordered.map { { id: it.id, name: it.name } },
        tags: @household.tags.order(:name).pluck(:name),
        repeating_expenses: @household.recurring_expenses.active.includes(:bucket).order(:description).map do |recurring|
          { description: recurring.description, amount: Money.format(recurring.amount), bucket: recurring.bucket.name }
        end,
        savings_balance: Money.format(@household.savings_balance),
        free_savings: Money.format(@household.free_savings)
      }
    end

    def get_savings
      fund = SavingsFundSerializer.call(@household)
      {
        **fund.slice(:balance, :set_aside, :free),
        goals: fund[:goals].map { it.slice(:name, :amount, :target_amount, :remaining).compact },
        movements: fund[:movements].first(50).map do
          { date: it[:occurred_on], description: it[:description], amount: it[:amount], balance_after: it[:balance_after],
            goal: it[:savings_goal_name] }.compact
        end
      }
    end

    def list_purchases
      @household.purchases.includes(:category, :bucket).order(:completed_at, :started_on).map { PurchaseSerializer.call(it) }
    end

    # Fills in the app's form: the action goes to the app, the values back to the model.
    def prefill_purchase_form(**)
      @action = Prefill::Purchase.new(@household).call(**)
      { prefilled: @action[:values], note: Prefill::Purchase::NOTE }
    end

    def prefill_expense_form(**)
      @action = Prefill::Expense.new(@household).action(**)
      { prefilled: @action[:values], note: "The new expense form will open filled in. Nothing is saved: tell the " \
                                           "user to check it and click \"Add expense\"." }
    end

    def prefill_income_form(**)
      @action = Prefill::IncomeSource.new(@household).action(**)
      { prefilled: @action[:values], note: "The Plan page will open with the \"Add income\" form filled in, " \
                                           "for the user to check and add." }
    end

    def prefill_bucket_form(**)
      @action = Prefill::Bucket.new(@household).action(**)
      { prefilled: @action[:values], note: "The Plan page will open with the \"Add bucket\" form filled in, " \
                                           "for the user to check and add." }
    end

    def plan_setup(**lists)
      @action = Prefill::Setup.new(@household).action(**lists.transform_values { it.map(&:stringify_keys) })
      { steps: @action[:steps].map { it[:title] }, skipped: @action[:skipped],
        note: "The app shows these steps; the user starts them and checks and saves each form, one by one " \
              "(or skips it). Nothing is saved yet. Tell the user briefly what the steps are." }
    end

    def find_month(month_id)
      month_id ? @household.months.find(month_id) : @household.current_month!
    end

    MAX_ITEMS = 40

    # Returns [keyword arguments, nil] or [nil, "what is wrong"].
    def validate(schema, input)
      input = input.to_h.deep_stringify_keys if input.respond_to?(:to_h) && !input.is_a?(String)
      return [ nil, "Input must be a JSON object." ] unless input.is_a?(Hash)

      problem = check_object(schema, input, nil)
      problem ? [ nil, problem ] : [ input.deep_symbolize_keys, nil ]
    end

    def check_object(schema, input, where)
      properties = schema[:properties]
      unknown = input.keys - properties.keys.map(&:to_s)
      return "Unknown parameter(s)#{where}: #{unknown.join(', ')}." if unknown.any?

      missing = schema[:required] - input.keys
      return "Missing parameter(s)#{where}: #{missing.join(', ')}." if missing.any?

      input.each do |key, value|
        problem = check(key, value, properties[key.to_sym])
        return "#{problem.delete_suffix('.')}#{where}." if problem
      end
      nil
    end

    def check(key, value, spec)
      case spec[:type]
      when "integer"
        "#{key} must be a whole number." unless value.is_a?(Integer)
      when "number" # amounts: models send 1500, 99.9 or "1500"; the tool checks the value itself
        "#{key} must be a number." unless value.is_a?(Numeric) || value.is_a?(String)
      when "boolean"
        "#{key} must be true or false." unless [ true, false ].include?(value)
      when "array"
        check_list(key, value, spec[:items])
      else # "string"
        return "#{key} must be text." unless value.is_a?(String)
        return "#{key} is too long." if value.length > 100

        "#{key} must be one of: #{spec[:enum].join(', ')}." if spec[:enum] && !spec[:enum].include?(value)
      end
    end

    def check_list(key, list, items)
      return "#{key} must be a list." unless list.is_a?(Array)
      return "#{key} has too many items (#{MAX_ITEMS} at most)." if list.size > MAX_ITEMS

      list.each_with_index do |item, index|
        return "#{key}[#{index}] must be an object." unless item.is_a?(Hash)

        problem = check_object(items, item, " in #{key}[#{index}]")
        return problem if problem
      end
      nil
    end

    def result(payload)
      json = payload.to_json
      if json.length > MAX_RESULT_CHARS
        json = { ok: true, truncated: true, note: "Result too large; ask for a narrower filter.",
                 data_preview: json[0, MAX_RESULT_CHARS] }.to_json
      end
      { content: json, is_error: false }
    end

    def error(message)
      { content: { ok: false, error: message }.to_json, is_error: true }
    end
  end
end
