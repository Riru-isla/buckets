require "rails_helper"

RSpec.describe Expense do
  let(:household) { create(:household) }
  let(:bucket) { create(:bucket, household: household) }
  let(:category) { household.categories.find_by!(name: "Hobbies") }
  let(:expense) { create(:expense, household: household, bucket: bucket, category: category) }

  it { is_expected.to belong_to(:month) }
  it { is_expected.to belong_to(:bucket) }
  it { is_expected.to belong_to(:category) }
  it { is_expected.to belong_to(:recurring_expense).optional }
  it { is_expected.to belong_to(:created_by).class_name("User").optional }
  it { is_expected.to define_enum_for(:status).with_values(expected: 0, confirmed: 1) }

  describe "validations" do
    it "requires a positive amount within decimal(12,2)" do
      expect(build(:expense, amount: 0)).not_to be_valid
      expect(build(:expense, amount: "-1")).not_to be_valid
      expect(build(:expense, amount: "10000000000")).not_to be_valid
    end

    it "requires a description of at most 100 characters, squished" do
      expect(build(:expense, description: "")).not_to be_valid
      expect(build(:expense, description: "x" * 101)).not_to be_valid
      expect(build(:expense, description: "  Games   Workshop ").description).to eq("Games Workshop")
    end

    it "limits the note length" do
      expect(build(:expense, note: "x" * 501)).not_to be_valid
    end

    it "requires a date once confirmed, but not while expected" do
      expect(build(:expense, spent_on: nil)).not_to be_valid
      expect(build(:expense, :expected)).to be_valid
    end

    it "rejects a bucket, category or month from another household" do
      foreign = build(:expense, household: household, bucket: create(:bucket), category: create(:category),
                                month: create(:household).current_month)
      expect(foreign).not_to be_valid
      expect(foreign.errors.attribute_names).to include(:bucket, :category, :month)
    end

    it "can be part of a purchase of the household that is still being paid" do
      purchase = create(:purchase, household: household)
      expect(build(:expense, household: household, bucket: bucket, purchase: purchase)).to be_valid
      expect(build(:expense, household: household, bucket: bucket, purchase: create(:purchase))).not_to be_valid

      purchase.update!(completed_at: Time.current)
      paid_off = build(:expense, household: household, bucket: bucket, purchase: purchase)
      expect(paid_off).not_to be_valid
      expect(paid_off.errors[:purchase]).to include("is already paid off")
    end

    it "rejects removed buckets" do
      bucket.archive!
      expect(build(:expense, household: household, bucket: bucket)).not_to be_valid
    end

    it "allows editing an expense whose bucket was removed later, unless moving it" do
      expense.update_column(:bucket_id, create(:bucket, household: household).tap(&:archive!).id)
      expect(expense.reload.update(amount: "30.00")).to be(true)
    end

    it "cannot be added to, changed in or deleted from a closed month" do
      expense.month.update!(status: :closed)

      expect(expense.reload.update(amount: "1.00")).to be(false)
      expect(expense.destroy).to be(false)
      expect(expense.errors[:month]).to include("is closed and can no longer be changed")
      expect(build(:expense, household: household, month: expense.month)).not_to be_valid
    end

    it "can be deleted while the month is open" do
      expense
      expect { expense.destroy }.to change(described_class, :count).by(-1)
    end
  end

  describe "tags" do
    it "creates household tags from names and reuses existing ones" do
      existing = create(:tag, household: household, name: "warhammer")
      expense.update!(tag_names: [ "Warhammer", "gift" ])

      expect(expense.reload.tag_names).to eq(%w[gift warhammer])
      expect(expense.tags).to include(existing)
      expect(household.tags.count).to eq(2)
    end

    it "replaces tags and can clear them" do
      expense.update!(tag_names: %w[a b])
      expense.update!(tag_names: %w[b c])
      expect(expense.reload.tag_names).to eq(%w[b c])

      expense.update!(tag_names: [])
      expect(expense.reload.tag_names).to eq([])
    end

    it "leaves tags alone when not assigned" do
      expense.update!(tag_names: %w[a])
      expense.update!(amount: "5.00")
      expect(expense.reload.tag_names).to eq(%w[a])
    end

    it "limits the number and length of tags" do
      expense.tag_names = (1..11).map { "t#{it}" }
      expect(expense).not_to be_valid
      expense.tag_names = [ "x" * 31 ]
      expect(expense).not_to be_valid
      expect(expense.errors[:tag_names]).to include("must each be at most 30 characters")
    end
  end

  describe "#confirm!" do
    let(:expected) { create(:expense, :expected, household: household, bucket: bucket, amount: "10.00") }

    it "marks it paid today with the planned amount" do
      travel_to Date.new(2026, 10, 20) do
        expected.confirm!
        expect(expected.reload).to have_attributes(status: "confirmed", amount: 10, spent_on: Date.new(2026, 10, 20))
      end
    end

    it "can record a different amount and date" do
      expected.confirm!(amount: "12.99", spent_on: "2026-10-03")
      expect(expected.reload).to have_attributes(amount: BigDecimal("12.99"), spent_on: Date.new(2026, 10, 3))
    end

    it "keeps a date that was already set" do
      expected.update!(spent_on: Date.new(2026, 10, 2))
      expected.confirm!
      expect(expected.reload.spent_on).to eq(Date.new(2026, 10, 2))
    end
  end

  describe "#repeats_monthly?" do
    it "is true only while linked to an active recurring expense" do
      expect(expense.repeats_monthly?).to be(false)

      recurring = create(:recurring_expense, household: household, bucket: bucket)
      expense.update!(recurring_expense: recurring)
      expect(expense.repeats_monthly?).to be(true)

      recurring.stop!
      expect(expense.reload.repeats_monthly?).to be(false)
    end
  end

  describe ".last_like" do
    it "finds the latest expense with the same description, ignoring case and spacing" do
      create(:expense, household: household, bucket: bucket, description: "Mercadona")
      latest = create(:expense, household: household, bucket: bucket, description: "MERCADONA")

      expect(household.expenses.last_like("  mercadona ")).to eq(latest)
      expect(household.expenses.last_like("Lidl")).to be_nil
      expect(household.expenses.last_like(nil)).to be_nil
    end
  end

  it ".newest_first puts expected (undated) expenses on top, then by date" do
    old = create(:expense, household: household, bucket: bucket, spent_on: 3.days.ago)
    recent = create(:expense, household: household, bucket: bucket, spent_on: Date.current)
    planned = create(:expense, :expected, household: household, bucket: bucket)

    expect(household.expenses.newest_first).to eq([ planned, recent, old ])
  end

  describe "#update_repeating!" do
    before { expense.update!(tag_names: %w[tv]) }

    it "starts repeating from the expense" do
      expense.update_repeating!(true)

      expect(expense.reload).to be_repeats_monthly
      expect(expense.recurring_expense).to have_attributes(description: expense.description, amount: expense.amount,
                                                           bucket: bucket, category: category, tag_names: %w[tv])
    end

    it "stops repeating, keeping the expense and its link" do
      expense.update_repeating!(true)
      recurring = expense.recurring_expense

      expense.update_repeating!(false)

      expect(recurring.reload).not_to be_active
      expect(expense.reload.recurring_expense).to eq(recurring)
    end

    it "does nothing when already in the requested state" do
      expect { expense.update_repeating!(false) }.not_to change(RecurringExpense, :count)
      expense.update_repeating!(true)
      expect { expense.update_repeating!(true) }.not_to change(RecurringExpense, :count)
    end

    it "starts a new repetition after a stopped one" do
      expense.update_repeating!(true)
      expense.update_repeating!(false)
      expect { expense.update_repeating!(true) }.to change(RecurringExpense.active, :count).by(1)
    end
  end
end
