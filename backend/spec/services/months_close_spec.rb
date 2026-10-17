require "rails_helper"

RSpec.describe Months::Close do
  let(:household) { travel_to(Date.new(2026, 10, 5)) { create(:household) } }
  let(:october) { household.current_month }
  let!(:day_to_day) { create(:bucket, household: household, name: "Day to day", monthly_amount: "1000.00") }
  let!(:fixed) { create(:bucket, household: household, name: "Fixed", monthly_amount: "800.00") }
  let!(:savings) { create(:bucket, :savings, household: household, name: "Savings", monthly_amount: "500.00") }
  let(:november_1st) { Date.new(2026, 11, 1) }

  def spend(bucket, amount, **attributes)
    create(:expense, household: household, bucket: bucket, amount: amount, **attributes)
  end

  def close(today: november_1st, **options)
    described_class.call(october, today: today, **options)
  end

  def allocation(month, bucket)
    month.bucket_allocations.find_by!(bucket: bucket)
  end

  describe "opening the next month" do
    it "closes the month and opens the following one with fresh allocations" do
      november = close

      expect(october.reload).to be_closed
      expect(october.closed_at).to be_present
      expect(november).to have_attributes(starts_on: november_1st, status: "open")
      expect(november.bucket_allocations.sum(:amount)).to eq(2300)
    end

    it "starts fresh in the current calendar month when months were skipped" do
      expect(close(today: Date.new(2027, 2, 14)).starts_on).to eq(Date.new(2027, 2, 1))
      expect(household.months.count).to eq(2)
    end

    it "opens the next month when closing early" do
      expect(close(today: Date.new(2026, 10, 31)).starts_on).to eq(november_1st)
    end

    it "refuses to close a month twice" do
      close
      expect { described_class.call(october.reload) }.to raise_error(described_class::NotOpen)
    end
  end

  describe "leftovers" do
    before do
      spend(day_to_day, "700.00")         # 300 left
      spend(fixed, "850.00")              # 50 over
      spend(day_to_day, "99.00", status: :expected, spent_on: nil) # expected doesn't count
    end

    it "carries a leftover over to the same bucket next month" do
      november = close(leftovers: [ { bucket_id: day_to_day.id, action: "carry_over" } ])

      expect(allocation(november, day_to_day)).to have_attributes(amount: 1300, carried_over: 300)
      expect(allocation(october, day_to_day)).to have_attributes(leftover_amount: 300, leftover_action: "carry_over")
    end

    it "moves a leftover to a savings bucket" do
      november = close(leftovers: [ { bucket_id: day_to_day.id, action: "to_savings", target_bucket_id: savings.id } ])

      expect(allocation(november, savings)).to have_attributes(amount: 800, carried_over: 300)
      expect(allocation(november, day_to_day)).to have_attributes(amount: 1000, carried_over: 0)
      expect(allocation(october, day_to_day)).to have_attributes(leftover_action: "to_savings",
                                                                 leftover_target_bucket_id: savings.id)
    end

    it "takes overspending from next month's bucket" do
      november = close(leftovers: [ { bucket_id: fixed.id, action: "carry_over" } ])
      expect(allocation(november, fixed)).to have_attributes(amount: 750, carried_over: -50)
    end

    it "covers overspending from savings" do
      november = close(leftovers: [ { bucket_id: fixed.id, action: "to_savings", target_bucket_id: savings.id } ])
      expect(allocation(november, savings)).to have_attributes(amount: 450, carried_over: -50)
    end

    it "never takes a bucket below zero" do
      spend(fixed, "2000.00")
      november = close(leftovers: [ { bucket_id: fixed.id, action: "carry_over" } ])
      expect(allocation(november, fixed)).to have_attributes(amount: 0, carried_over: -2050)
    end

    # The combination from the first real try: savings' own leftover is left alone
    # while other buckets add to and take from savings.
    it "handles savings being left alone while other buckets move money in and out of it" do
      spend(savings, "200.00") # 300 left in savings

      november = close(leftovers: [
        { bucket_id: savings.id, action: "none" },
        { bucket_id: fixed.id, action: "to_savings", target_bucket_id: savings.id },
        { bucket_id: day_to_day.id, action: "to_savings", target_bucket_id: savings.id }
      ])

      expect(allocation(november, savings)).to have_attributes(amount: 750, carried_over: 250) # 500 + 300 - 50
      expect(allocation(november, fixed)).to have_attributes(amount: 800, carried_over: 0)
      expect(allocation(november, day_to_day)).to have_attributes(amount: 1000, carried_over: 0)
      expect(allocation(october, savings)).to have_attributes(leftover_amount: 300, leftover_action: "none")
    end

    it "gives the same result whatever order the decisions arrive in" do
      decisions = [
        { bucket_id: savings.id, action: "carry_over" },
        { bucket_id: fixed.id, action: "to_savings", target_bucket_id: savings.id },
        { bucket_id: day_to_day.id, action: "to_savings", target_bucket_id: savings.id }
      ]
      november = close(leftovers: decisions.reverse)
      expect(allocation(november, savings)).to have_attributes(amount: 1250, carried_over: 750) # 500 + 500 + 300 - 50
    end

    it "adds up several leftovers going to the same savings bucket" do
      november = close(leftovers: [
        { bucket_id: day_to_day.id, action: "to_savings", target_bucket_id: savings.id },
        { bucket_id: savings.id, action: "carry_over" }
      ])
      expect(allocation(november, savings)).to have_attributes(amount: 1300, carried_over: 800)
    end

    it "leaves leftovers alone with 'none' or when no decision is given" do
      november = close(leftovers: [ { bucket_id: day_to_day.id, action: "none" } ])

      expect(november.bucket_allocations.sum(:carried_over)).to eq(0)
      expect(allocation(october, day_to_day)).to have_attributes(leftover_amount: 300, leftover_action: "none")
      expect(allocation(october, fixed)).to have_attributes(leftover_amount: -50, leftover_action: "none")
    end

    it "records 'none' for buckets spent exactly, whatever was asked" do
      spend(savings, "500.00")
      close(leftovers: [ { bucket_id: savings.id, action: "carry_over" } ])
      expect(allocation(october, savings)).to have_attributes(leftover_amount: 0, leftover_action: "none")
    end
  end

  describe "unpaid expected expenses" do
    let!(:one_off) { spend(fixed, "40.00", status: :expected, spent_on: nil, description: "Car repair") }
    let!(:never_paid) { spend(fixed, "20.00", status: :expected, spent_on: nil, description: "Gym") }

    it "moves the chosen ones to the next month and leaves the rest as never paid" do
      november = close(move_expected_expense_ids: [ one_off.id.to_s ])

      expect(one_off.reload.month).to eq(november)
      expect(one_off).to be_expected
      expect(never_paid.reload.month).to eq(october)
    end

    it "rejects ids that aren't unpaid expected expenses of this month" do
      paid = spend(fixed, "10.00")
      foreign = create(:expense, :expected)

      [ paid.id, foreign.id ].each do |id|
        expect { close(move_expected_expense_ids: [ id ]) }.to raise_error(described_class::InvalidInstructions)
      end
      expect(october.reload).to be_open
    end
  end

  describe "planning the new month" do
    let!(:job) { create(:income_source, household: household, name: "Job", expected_amount: "3000.00") }

    it "adjusts bucket amounts and expected income for the new month only" do
      spend(day_to_day, "700.00")
      november = close(
        leftovers: [ { bucket_id: day_to_day.id, action: "carry_over" } ],
        plan: { buckets: [ { bucket_id: day_to_day.id, amount: "1100.00" } ],
                incomes: [ { income_source_id: job.id.to_s, expected_amount: "3200.00" } ] }
      )

      expect(allocation(november, day_to_day)).to have_attributes(amount: 1100, carried_over: 300)
      expect(november.income_entries.find_by!(income_source: job).expected_amount).to eq(3200)
      expect(day_to_day.reload.monthly_amount).to eq(1000)
      expect(job.reload.expected_amount).to eq(3000)
    end

    it "adds new income sources, which also apply to later months" do
      november = close(plan: { new_incomes: [ { name: "Freelance", expected_amount: "400.00" } ] })

      freelance = household.income_sources.find_by!(name: "Freelance")
      expect(freelance.expected_amount).to eq(400)
      expect(november.expected_income).to eq(3400)
      expect(october.income_entries.where(income_source: freelance)).to be_empty
    end

    it "rejects unknown buckets or income sources and invalid amounts, changing nothing" do
      [
        { buckets: [ { bucket_id: create(:bucket).id, amount: "1.00" } ] },
        { incomes: [ { income_source_id: create(:income_source).id, expected_amount: "1.00" } ] }
      ].each do |plan|
        october.reload # a failed attempt leaves the in-memory record marked closed
        expect { close(plan: plan) }.to raise_error(described_class::InvalidInstructions, /not part of the new month/)
      end
      october.reload
      expect { close(plan: { buckets: [ { bucket_id: fixed.id, amount: "-5" } ] }) }
        .to raise_error(ActiveRecord::RecordInvalid)
      october.reload
      expect { close(plan: { new_incomes: [ { name: "", expected_amount: "1" } ] }) }
        .to raise_error(ActiveRecord::RecordInvalid)

      expect(october.reload).to be_open
      expect(household.months.count).to eq(1)
      expect(household.income_sources.count).to eq(1)
    end
  end

  describe ".preview" do
    it "returns the would-be next month and saves nothing" do
      spend(day_to_day, "700.00")
      options = { today: november_1st, leftovers: [ { bucket_id: day_to_day.id, action: "to_savings", target_bucket_id: savings.id } ],
                  plan: { new_incomes: [ { name: "Freelance", expected_amount: "400.00" } ] } }

      preview = described_class.preview(october, **options) do |november|
        { starts_on: november.starts_on, savings: allocation(november, savings).amount, income: november.expected_income }
      end

      expect(preview).to eq(starts_on: november_1st, savings: 800, income: 400)
      expect(october).to be_open # reloaded by preview
      expect(october.reload).to be_open
      expect(allocation(october, day_to_day).leftover_action).to be_nil
      expect(household.months.count).to eq(1)
      expect(household.income_sources.count).to eq(0)
    end

    it "raises the same errors as closing" do
      expect { described_class.preview(october, leftovers: [ { bucket_id: day_to_day.id, action: "x" } ]) { nil } }
        .to raise_error(described_class::InvalidInstructions)
    end
  end

  describe "invalid instructions" do
    it "rejects buckets that aren't part of the month" do
      expect { close(leftovers: [ { bucket_id: create(:bucket).id, action: "carry_over" } ]) }
        .to raise_error(described_class::InvalidInstructions, /not part of this month/)
    end

    it "rejects unknown actions" do
      expect { close(leftovers: [ { bucket_id: day_to_day.id, action: "spend_it" } ]) }
        .to raise_error(described_class::InvalidInstructions, /Unknown leftover action/)
    end

    it "requires a savings bucket of the household as target" do
      [ nil, "", fixed.id, create(:bucket, :savings).id ].each do |target|
        expect { close(leftovers: [ { bucket_id: day_to_day.id, action: "to_savings", target_bucket_id: target } ]) }
          .to raise_error(described_class::InvalidInstructions, /savings bucket/)
      end
    end

    it "changes nothing when invalid" do
      spend(day_to_day, "100.00")
      expect { close(leftovers: [ { bucket_id: day_to_day.id, action: "spend_it" } ]) }.to raise_error(described_class::InvalidInstructions)
      expect(october.reload).to be_open
      expect(allocation(october, day_to_day).leftover_action).to be_nil
      expect(household.months.count).to eq(1)
    end
  end
end
