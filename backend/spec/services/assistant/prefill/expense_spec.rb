require "rails_helper"

RSpec.describe Assistant::Prefill::Expense do
  subject(:prefill) { described_class.new(household) }

  let(:household) { create(:household) }
  let!(:day_to_day) { create(:bucket, household: household, name: "Day to day") }
  let(:groceries) { household.categories.find_by!(name: "Groceries") }

  it "fills in the expense, matching the suggested bucket and category" do
    expect(prefill.call(description: "  Supermercado  Ejemplo ", amount: 15.25, spent_on: 3.days.ago.to_date.iso8601,
                        bucket: "day to day", category: "GROCERIES", note: " milk, bread "))
      .to eq(description: "Supermercado Ejemplo", amount: "15.25", spent_on: 3.days.ago.to_date.iso8601,
             bucket_id: day_to_day.id, category_id: groceries.id, note: "milk, bread")
  end

  it "prefers what the user chose last time for the same description" do
    other = create(:bucket, household: household)
    create(:expense, household: household, description: "Mercadona", bucket: other, category: groceries)
      .tap { it.update!(tag_names: %w[food]) }

    expect(prefill.call(description: "mercadona", amount: "12,50", bucket: "Day to day", category: "Shopping"))
      .to eq(description: "mercadona", amount: "12.50", bucket_id: other.id, category_id: groceries.id, tags: %w[food])
  end

  it "leaves out unknown names, empty values and dates older than a year" do
    expect(prefill.call(description: "x" * 120, amount: 1, bucket: "Nope", category: "", spent_on: "2020-01-01", note: " "))
      .to eq(description: "x" * 100, amount: "1.00")
  end

  it "explains what to fix" do
    {
      { description: " ", amount: 1 } => "description can't be empty.",
      { description: "x", amount: 0 } => "amount must be more than 0.",
      { description: "x", amount: "lots" } => "amount must be an amount like 15.25.",
      { description: "x", amount: 1, spent_on: "14/10/2026" } => "spent_on must be a date like 2026-10-14.",
      { description: "x", amount: 1, spent_on: 1.day.from_now.to_date.iso8601 } => /is in the future/
    }.each do |args, message|
      expect { prefill.call(**args) }.to raise_error(described_class::Invalid, message)
    end
  end
end
