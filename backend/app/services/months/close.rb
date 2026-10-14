module Months
  # Closes the household's open month and opens the next one.
  #
  # The next month is the later of "the month after" and "the current calendar
  # month": if the app wasn't used for a while, we start fresh in the current
  # month instead of creating the skipped ones.
  #
  # Surplus handling (carry over / move to savings / leave) comes with the
  # month-end flow.
  class Close
    class NotOpen < StandardError; end

    def self.call(month, today: Date.current)
      raise NotOpen, "Month is already closed" unless month.open?

      Month.transaction do
        month.update!(status: :closed, closed_at: Time.current)
        next_start = [ month.starts_on.next_month, today.beginning_of_month ].max
        Month.open_for!(month.household, next_start)
      end
    end
  end
end
