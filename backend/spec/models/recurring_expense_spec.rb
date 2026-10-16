require "rails_helper"

RSpec.describe RecurringExpense do
  let(:household) { create(:household) }
  let(:recurring) { create(:recurring_expense, household: household, tag_names: "TV, family") }

  it { is_expected.to belong_to(:bucket) }
  it { is_expected.to belong_to(:category) }
  it { is_expected.to have_many(:expenses).dependent(:nullify) }

  it "validates amount and description" do
    expect(build(:recurring_expense, amount: 0)).not_to be_valid
    expect(build(:recurring_expense, description: "")).not_to be_valid
  end

  it "normalizes tag names" do
    expect(recurring.tag_names).to eq(%w[tv family])
  end

  it "limits the number of tags" do
    expect(build(:recurring_expense, tag_names: (1..11).map { "t#{it}" })).not_to be_valid
  end

  it "rejects a bucket or category from another household" do
    foreign = build(:recurring_expense, household: household, bucket: create(:bucket), category: create(:category))
    expect(foreign).not_to be_valid
    expect(foreign.errors.attribute_names).to include(:bucket, :category)
  end

  it "builds an expected expense for a month" do
    expense = recurring.expected_expense_for(household.current_month)
    expense.save!

    expect(expense).to have_attributes(status: "expected", amount: 10, description: "Netflix", spent_on: nil,
                                       bucket: recurring.bucket, category: recurring.category)
    expect(expense.tag_names).to eq(%w[family tv])
  end

  it "stops repeating" do
    recurring.stop!
    expect(recurring).not_to be_active
    expect(described_class.active).not_to include(recurring)
  end
end
