module Insights
  # Where the money went in a month, compared with the month before and with
  # the average of the previous months. Only paid (confirmed) expenses count.
  # An open month is "so far": the UI says so when comparing.
  class Report
    TREND_MONTHS = 6     # months shown in trends, the reported one included
    AVERAGE_MONTHS = 3   # months before the reported one used for "usual"
    CHANGES = 3          # biggest increases and decreases explained
    CHANGE_THRESHOLD = BigDecimal("10") # smaller month-to-month differences are noise
    EXPLAINING = 5       # expenses listed per change

    def self.call(month)
      new(month).call
    end

    def initialize(month)
      @month = month
      @household = month.household
      @months = @household.months.where(starts_on: ..month.starts_on).order(:starts_on).last(TREND_MONTHS)
      @previous = @months[-2]
      @average_months = @months[0...-1].last(AVERAGE_MONTHS)
      expenses = Expense.confirmed.where(month_id: @months.map(&:id))
      @by_category = expenses.group(:month_id, :category_id).sum(:amount)
      @by_bucket = expenses.group(:month_id, :bucket_id).sum(:amount)
      @spent = expenses.group(:month_id).sum(:amount)
      @purchases = expenses.where.not(purchase_id: nil).group(:month_id).sum(:amount)
      @income = IncomeEntry.where(month_id: @months.map(&:id)).group(:month_id).sum(:real_amount)
      @expected_income = IncomeEntry.where(month_id: @months.map(&:id)).group(:month_id).sum(:expected_amount)
      @planned = BucketAllocation.where(month_id: @months.map(&:id)).group(:month_id).sum(:amount)
      @saved = SavingsMovement.where(month_id: @months.map(&:id), kind: %i[month_leftover overspending_cover])
                              .group(:month_id).sum(:amount)
    end

    def call
      {
        month: month_info(@month).merge(so_far: @month.open?),
        previous: @previous && month_info(@previous),
        average_of: @average_months.size,
        change_threshold: money(CHANGE_THRESHOLD),
        totals: totals,
        buckets: buckets,
        categories: categories,
        changes: changes,
        tags: tags,
        trend: trend
      }
    end

    private

    def month_info(month)
      { id: month.id, year: month.starts_on.year, month: month.starts_on.month, status: month.status }
    end

    def totals
      {
        income: money(@income[@month.id]),
        spent: money(@spent[@month.id]),
        previous_spent: (money(@spent[@previous.id]) if @previous),
        average_spent: average { |m| @spent[m.id] },
        purchase_payments: money(@purchases[@month.id]),
        # Leftovers sent to the savings fund at close (nil while the month is open).
        saved: (money(@saved[@month.id]) if @month.closed?),
        savings_balance: money(@household.savings_balance)
      }
    end

    def buckets
      @month.bucket_allocations.includes(:bucket).sort_by { [ it.bucket.position, it.bucket_id ] }.map do |allocation|
        comparison(allocation.bucket_id, @by_bucket).merge(
          bucket_id: allocation.bucket_id, name: allocation.bucket.name, color: allocation.bucket.color,
          planned: money(allocation.amount)
        )
      end
    end

    def categories
      ids = @by_category.filter_map { |(month_id, category_id), amount| category_id if amount.positive? && relevant?(month_id) }
      names = @household.categories.where(id: ids.uniq).pluck(:id, :name).to_h
      rows = names.map do |id, name|
        comparison(id, @by_category).merge(
          category_id: id, name: name,
          trend: @months.map { |m| money(@by_category[[ m.id, id ]]) }
        )
      end
      rows.sort_by { [ -BigDecimal(it[:spent]), it[:name] ] }
    end

    # Categories with the biggest change vs the previous month (at least
    # CHANGE_THRESHOLD either way), with the expenses that explain it: what's
    # new or bigger this month for an increase, what didn't come back for a
    # decrease.
    def changes
      return [] unless @previous

      deltas = categories.map { |c| [ c, BigDecimal(c[:spent]) - BigDecimal(c[:previous_spent]) ] }.select { it[1].abs >= CHANGE_THRESHOLD }
      increases = deltas.select { it[1].positive? }.sort_by { -it[1] }.first(CHANGES)
      decreases = deltas.select { it[1].negative? }.sort_by { it[1] }.first(CHANGES)
      (increases + decreases).map do |category, delta|
        { category_id: category[:category_id], name: category[:name], change: money(delta),
          expenses: explaining(category[:category_id], delta.positive?) }
      end
    end

    # Compares the category's expenses per description ("Lidl", "Rent") and
    # returns the ones that moved the total in the direction of the change:
    #   new: not there last month · gone: not there this month
    #   more / less: there both months, different total
    #   not_paid_yet: gone, but still expected this month
    def explaining(category_id, increase)
      now = per_description(@month, category_id)
      before = per_description(@previous, category_id)
      expected = @month.expenses.expected.where(category_id: category_id).pluck(:description).map(&:downcase).to_set

      rows = (now.keys | before.keys).map do |key|
        current, earlier = now[key], before[key]
        delta = (current&.dig(:amount) || 0) - (earlier&.dig(:amount) || 0)
        kind = if earlier.nil? then "new"
        elsif current.nil? then expected.include?(key) ? "not_paid_yet" : "gone"
        else delta.positive? ? "more" : "less"
        end
        { description: (current || earlier)[:description], change: delta, kind: kind,
          times: current&.dig(:times) || 0, previous_times: earlier&.dig(:times) || 0 }
      end
      rows.select { increase ? it[:change].positive? : it[:change].negative? }
          .sort_by { -it[:change].abs }.first(EXPLAINING)
          .map { it.merge(change: money(it[:change])) }
    end

    def per_description(month, category_id)
      Expense.confirmed.where(month: month, category_id: category_id).group_by { it.description.downcase }
             .transform_values { |list| { description: list.first.description, amount: list.sum(&:amount), times: list.size } }
    end

    def tags
      rows = ExpenseTag.joins(:tag, :expense).merge(Expense.confirmed)
                       .where(expenses: { month_id: @months.map(&:id) })
                       .group("tags.name", "expenses.month_id").sum("expenses.amount")
      names = rows.keys.map(&:first).uniq
      names.map do |name|
        {
          name: name,
          spent: money(rows[[ name, @month.id ]]),
          previous_spent: money(@previous && rows[[ name, @previous.id ]]),
          total: money(@months.sum { |m| rows[[ name, m.id ]] || 0 }),
          months: @months.size
        }
      end.reject { BigDecimal(it[:total]).zero? }.sort_by { [ -BigDecimal(it[:spent]), -BigDecimal(it[:total]), it[:name] ] }
    end

    # Per month: what was planned in buckets and spent, income (expected and
    # real) and what went to savings at close.
    def trend
      @months.map do |m|
        month_info(m).merge(
          planned: money(@planned[m.id]), spent: money(@spent[m.id]),
          income: money(@income[m.id]), expected_income: money(@expected_income[m.id]),
          saved: (money(@saved[m.id]) if m.closed?), so_far: m.open?
        )
      end
    end

    def comparison(id, sums)
      {
        spent: money(sums[[ @month.id, id ]]),
        previous_spent: money(@previous && sums[[ @previous.id, id ]]),
        average_spent: average { |m| sums[[ m.id, id ]] }
      }
    end

    # Average over the months before the reported one; nil without history.
    def average
      return if @average_months.empty?

      money(@average_months.sum { |m| yield(m) || 0 } / @average_months.size)
    end

    # Categories are listed when used this month or the previous one.
    def relevant?(month_id)
      [ @month, @previous ].compact.map(&:id).include?(month_id)
    end

    def money(amount)
      Money.format((amount || 0).round(2))
    end
  end
end
