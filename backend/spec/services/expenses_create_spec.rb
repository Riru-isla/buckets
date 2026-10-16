require "rails_helper"

RSpec.describe Expenses::Create do
  let(:household) { create(:household) }
  let(:user) { create(:user, household: household) }
  let(:bucket) { create(:bucket, household: household) }
  let(:category) { household.categories.find_by!(name: "Subscriptions") }
  let(:attributes) do
    { bucket_id: bucket.id, category_id: category.id, description: "Netflix", amount: "10.00", tag_names: %w[tv] }
  end

  it "adds a confirmed expense to the open month, dated today, by the user" do
    expense = described_class.call(household: household, user: user, attributes: attributes)

    expect(expense).to be_persisted
    expect(expense).to have_attributes(month: household.current_month, status: "confirmed",
                                       spent_on: Date.current, created_by: user, recurring_expense: nil)
  end

  it "keeps an explicit date and leaves expected expenses undated" do
    dated = described_class.call(household: household, user: user, attributes: attributes.merge(spent_on: "2026-10-01"))
    planned = described_class.call(household: household, user: user, attributes: attributes.merge(status: "expected"))

    expect(dated.spent_on).to eq(Date.new(2026, 10, 1))
    expect(planned.spent_on).to be_nil
  end

  it "creates a recurring expense when it repeats monthly" do
    expense = described_class.call(household: household, user: user, attributes: attributes, repeats_monthly: true)

    expect(expense.recurring_expense).to have_attributes(description: "Netflix", amount: 10, bucket: bucket,
                                                         category: category, tag_names: %w[tv])
    expect(expense).to be_repeats_monthly
  end

  it "creates nothing when the expense is invalid" do
    expect do
      described_class.call(household: household, user: user, attributes: attributes.merge(amount: "0"),
                           repeats_monthly: true)
    end.to raise_error(ActiveRecord::RecordInvalid)

    expect(household.expenses.count + household.recurring_expenses.count).to eq(0)
  end
end
