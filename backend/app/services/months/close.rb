module Months
  # Closes the household's open month and opens the next one, applying what
  # the user decided for each bucket's leftover and for unpaid expected expenses.
  #
  # The next month is the later of "the month after" and "the current calendar
  # month": if the app wasn't used for a while, we start fresh in the current
  # month instead of creating the skipped ones.
  #
  #   leftovers: [{ bucket_id:, action: "carry_over" | "to_savings" | "none" }]
  #              carry_over: add to (or take from) the same bucket next month
  #              to_savings: send it to the savings fund (or cover overspending from it)
  #              Buckets left out are treated as "none".
  #   move_expected_expense_ids: unpaid expected expenses to move to the next
  #              month. The others stay in the closed month as never paid.
  #   plan:      adjustments for the new month only (defaults are untouched):
  #              { buckets:     [{ bucket_id:, amount: }],
  #                incomes:     [{ income_source_id:, expected_amount: }],
  #                new_incomes: [{ name:, expected_amount: }] }  (these become regular sources)
  #
  # Everything happens in one transaction: invalid input changes nothing.
  class Close
    class NotOpen < StandardError; end
    class InvalidInstructions < StandardError; end

    # paid_on: when the next month's paycheck arrived, the day it starts (default today).
    def self.call(month, today: Date.current, leftovers: [], move_expected_expense_ids: [], plan: {}, paid_on: nil)
      new(month, today, leftovers, move_expected_expense_ids, plan, paid_on).call
    end

    # Runs the whole close and yields the would-be next month, then rolls
    # everything back. Lets the user see exactly what they'll get before
    # committing. Returns the block's result.
    def self.preview(month, **options)
      result = nil
      Month.transaction do
        result = yield call(month, **options)
        raise ActiveRecord::Rollback
      end
      month.reload # the rollback undid the database, not the in-memory record
      result
    end

    def initialize(month, today, leftovers, move_expected_expense_ids, plan, paid_on)
      @month = month
      @today = today
      @paid_on = paid_on.presence || today
      @leftovers = leftovers
      @move_ids = move_expected_expense_ids.map(&:to_i)
      @plan = plan
    end

    def call
      raise NotOpen, "Month is already closed" unless @month.open?

      instructions = validated_instructions
      paid_on = validated_paid_on
      to_move = expenses_to_move

      Month.transaction do
        allocations = @month.bucket_allocations.includes(:bucket).to_a
        allocations.each { |allocation| record_decision(allocation, instructions[allocation.bucket_id]) }
        @month.update!(status: :closed, closed_at: Time.current)

        move_to_savings(allocations)
        settle_purchases
        next_month = Month.open_for!(@month.household, next_start, opened_on: paid_on)
        allocations.each { |allocation| carry(allocation, next_month) }
        to_move.each { |expense| expense.update!(month: next_month) }
        apply_plan(next_month)
        next_month
      end
    end

    private

    def apply_plan(next_month)
      Array(@plan[:buckets]).each do |change|
        allocation = next_month.bucket_allocations.find_by(bucket_id: change[:bucket_id].to_i)
        invalid!("Bucket #{change[:bucket_id]} is not part of the new month") unless allocation
        allocation.update!(amount: change[:amount])
      end
      Array(@plan[:incomes]).each do |change|
        entry = next_month.income_entries.find_by(income_source_id: change[:income_source_id].to_i)
        invalid!("Income source #{change[:income_source_id]} is not part of the new month") unless entry
        entry.update!(expected_amount: change[:expected_amount])
      end
      # New sources join the (now open) next month automatically.
      Array(@plan[:new_incomes]).each do |income|
        @month.household.income_sources.create!(name: income[:name], expected_amount: income[:expected_amount])
      end
    end

    def next_start
      [ @month.starts_on.next_month, @today.beginning_of_month ].max
    end

    # A real date, not in the future, and not before this month started.
    def validated_paid_on
      day = @paid_on.is_a?(Date) ? @paid_on : Date.iso8601(@paid_on.to_s)
      invalid!("The paycheck date can't be in the future") if day > @today
      invalid!("The paycheck date can't be before #{@month.opened_on.strftime('%-d %B')}, when this month started") if day < @month.opened_on
      day
    rescue Date::Error
      invalid!("The paycheck date must be a date like 2026-10-28")
    end

    def validated_instructions
      bucket_ids = @month.bucket_allocations.pluck(:bucket_id)

      @leftovers.to_h do |instruction|
        bucket_id = instruction[:bucket_id].to_i
        action = instruction[:action].to_s

        invalid!("Bucket #{bucket_id} is not part of this month") unless bucket_ids.include?(bucket_id)
        invalid!("Unknown leftover action \"#{action}\"") unless BucketAllocation::LEFTOVER_ACTIONS.include?(action)

        [ bucket_id, action ]
      end
    end

    def expenses_to_move
      expenses = @month.expenses.expected.where(id: @move_ids).to_a
      invalid!("Only unpaid expected expenses of this month can be moved") if expenses.size != @move_ids.uniq.size
      expenses
    end

    def record_decision(allocation, action)
      leftover = allocation.leftover
      allocation.update!(leftover_amount: leftover, leftover_action: leftover.zero? || action.nil? ? "none" : action)
    end

    # Leftovers go in before overspending is covered, so this month's
    # leftovers can pay for this month's overspending.
    def move_to_savings(allocations)
      label = @month.starts_on.strftime("%B %Y")
      allocations.select { it.leftover_action == "to_savings" }.sort_by { -it.leftover_amount }.each do |allocation|
        leftover = allocation.leftover_amount
        name = allocation.bucket.name
        SavingsMovement.record!(
          household: @month.household, amount: leftover, occurred_on: [ @month.ends_on, @today ].min,
          month: @month, bucket: allocation.bucket,
          kind: leftover.positive? ? :month_leftover : :overspending_cover,
          description: leftover.positive? ? "Leftover from #{name}, #{label}" : "Covered #{name} overspending, #{label}"
        )
      end
    rescue SavingsMovement::InsufficientFunds => e
      invalid!("Not enough savings to cover the overspending. #{e.message}.")
    end

    # Adds the closed month's paid purchase payments to each purchase's stored
    # total (the month is closed already, so they aren't counted twice), and
    # completes the ones now paid off before the next month expects payments.
    def settle_purchases
      paid = @month.expenses.confirmed.where.not(purchase_id: nil).group(:purchase_id).sum(:amount)
      @month.household.purchases.where(id: paid.keys).find_each do |purchase|
        purchase.update!(paid_amount: purchase.paid_amount + paid[purchase.id])
        purchase.complete_if_paid!
      end
    end

    def carry(allocation, next_month)
      return unless allocation.leftover_action == "carry_over"

      next_month.bucket_allocations.find_by!(bucket_id: allocation.bucket_id).receive_carry!(allocation.leftover_amount)
    end

    def invalid!(message)
      raise InvalidInstructions, message
    end
  end
end
