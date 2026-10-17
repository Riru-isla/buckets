module Months
  # Closes the household's open month and opens the next one, applying what
  # the user decided for each bucket's leftover and for unpaid expected expenses.
  #
  # The next month is the later of "the month after" and "the current calendar
  # month": if the app wasn't used for a while, we start fresh in the current
  # month instead of creating the skipped ones.
  #
  #   leftovers: [{ bucket_id:, action: "carry_over" | "to_savings" | "none", target_bucket_id: }]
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

    def self.call(month, today: Date.current, leftovers: [], move_expected_expense_ids: [], plan: {})
      new(month, today, leftovers, move_expected_expense_ids, plan).call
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

    def initialize(month, today, leftovers, move_expected_expense_ids, plan)
      @month = month
      @today = today
      @leftovers = leftovers
      @move_ids = move_expected_expense_ids.map(&:to_i)
      @plan = plan
    end

    def call
      raise NotOpen, "Month is already closed" unless @month.open?

      instructions = validated_instructions
      to_move = expenses_to_move

      Month.transaction do
        allocations = @month.bucket_allocations.includes(:bucket).to_a
        allocations.each { |allocation| record_decision(allocation, instructions[allocation.bucket_id]) }
        @month.update!(status: :closed, closed_at: Time.current)

        next_month = Month.open_for!(@month.household, next_start)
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

    def validated_instructions
      bucket_ids = @month.bucket_allocations.pluck(:bucket_id)
      savings_ids = @month.household.buckets.active.savings.pluck(:id)

      @leftovers.to_h do |instruction|
        bucket_id = instruction[:bucket_id].to_i
        action = instruction[:action].to_s
        target_id = instruction[:target_bucket_id].presence&.to_i

        invalid!("Bucket #{bucket_id} is not part of this month") unless bucket_ids.include?(bucket_id)
        invalid!("Unknown leftover action \"#{action}\"") unless BucketAllocation::LEFTOVER_ACTIONS.include?(action)
        if action == "to_savings" && !savings_ids.include?(target_id)
          invalid!("Choose a savings bucket to move the leftover to")
        end

        [ bucket_id, { action: action, target_id: (target_id if action == "to_savings") } ]
      end
    end

    def expenses_to_move
      expenses = @month.expenses.expected.where(id: @move_ids).to_a
      invalid!("Only unpaid expected expenses of this month can be moved") if expenses.size != @move_ids.uniq.size
      expenses
    end

    def record_decision(allocation, instruction)
      leftover = allocation.leftover
      action = leftover.zero? || instruction.nil? ? "none" : instruction[:action]
      allocation.update!(
        leftover_amount: leftover,
        leftover_action: action,
        leftover_target_bucket_id: (instruction[:target_id] if action == "to_savings")
      )
    end

    def carry(allocation, next_month)
      target_id = case allocation.leftover_action
      when "carry_over" then allocation.bucket_id
      when "to_savings" then allocation.leftover_target_bucket_id
      else return
      end
      next_month.bucket_allocations.find_by!(bucket_id: target_id).receive_carry!(allocation.leftover_amount)
    end

    def invalid!(message)
      raise InvalidInstructions, message
    end
  end
end
