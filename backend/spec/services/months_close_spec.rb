require "rails_helper"

RSpec.describe Months::Close do
  let(:household) { travel_to(Date.new(2026, 10, 5)) { create(:household) } }
  let(:october) { household.current_month }

  before { create(:bucket, household: household, name: "Day to day", monthly_amount: "1000.00") }

  it "closes the month and opens the following one with fresh allocations" do
    november = described_class.call(october, today: Date.new(2026, 11, 1))

    expect(october.reload).to be_closed
    expect(october.closed_at).to be_present
    expect(november).to have_attributes(starts_on: Date.new(2026, 11, 1), status: "open")
    expect(november.bucket_allocations.sum(:amount)).to eq(1000)
  end

  it "starts fresh in the current calendar month when months were skipped" do
    next_month = described_class.call(october, today: Date.new(2027, 2, 14))
    expect(next_month.starts_on).to eq(Date.new(2027, 2, 1))
    expect(household.months.count).to eq(2)
  end

  it "opens the next month when closing early" do
    expect(described_class.call(october, today: Date.new(2026, 10, 31)).starts_on).to eq(Date.new(2026, 11, 1))
  end

  it "refuses to close a month twice" do
    described_class.call(october, today: Date.new(2026, 11, 1))
    expect { described_class.call(october.reload) }.to raise_error(described_class::NotOpen)
  end
end
