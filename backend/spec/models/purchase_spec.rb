require "rails_helper"

RSpec.describe Purchase do
  let(:household) { travel_to(Date.new(2026, 10, 5)) { create(:household) } }
  let(:bucket) { create(:bucket, household: household, name: "Savings & payments") }
  let(:category) { household.categories.find_by!(name: "Shopping") }
  let(:purchase) do
    create(:purchase, household: household, category: category, bucket: bucket, name: "iPhone",
                      total_amount: "1300.00", monthly_amount: "200.00")
  end

  def pay_from_bucket(amount, status: :confirmed)
    create(:expense, household: household, bucket: bucket, category: category, purchase: purchase,
                     amount: amount, status: status, spent_on: (Date.current if status == :confirmed))
  end

  describe "associations and validations" do
    subject { build(:purchase, household: household) }

    it { is_expected.to belong_to(:household) }
    it { is_expected.to belong_to(:category) }
    it { is_expected.to belong_to(:bucket).optional }
    it { is_expected.to have_many(:purchase_payments).dependent(:delete_all) }
    it { is_expected.to have_many(:expenses).dependent(:restrict_with_error) }
    it { is_expected.to have_many(:recurring_expenses).dependent(:restrict_with_error) }
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_length_of(:name).is_at_most(100) }
    it { is_expected.to validate_length_of(:note).is_at_most(500) }

    it "requires a positive total and monthly amount" do
      expect(build(:purchase, total_amount: 0)).not_to be_valid
      expect(build(:purchase, :monthly, monthly_amount: "-1")).not_to be_valid
    end

    it "needs a bucket for the monthly payment" do
      purchase = build(:purchase, household: household, monthly_amount: "50.00")
      expect(purchase).not_to be_valid
      expect(purchase.errors[:bucket]).to include("must be chosen for the monthly payment")
    end

    it "rejects a category or bucket from another household" do
      foreign = build(:purchase, household: household, category: create(:category), bucket: create(:bucket))
      expect(foreign).not_to be_valid
      expect(foreign.errors.attribute_names).to include(:category, :bucket)
    end
  end

  describe "what is paid and left" do
    it "adds the open month's paid bucket payments to the stored amount" do
      purchase.update!(paid_amount: 300)
      pay_from_bucket("200.00")
      pay_from_bucket("200.00", status: :expected)

      expect(purchase.paid_this_month).to eq(200)
      expect(purchase.paid_total).to eq(500)
      expect(purchase.remaining).to eq(800)
    end

    it "never shows a negative remaining" do
      purchase.update!(paid_amount: 1500)
      expect(purchase.remaining).to eq(0)
    end

    it "counts nothing extra while no month is open" do
      pay_from_bucket("200.00")
      household.current_month.update!(status: :closed)
      expect(purchase.paid_this_month).to eq(0)
    end
  end

  describe "#update_plan!" do
    it "creates the monthly payment in the chosen bucket" do
      purchase.update_plan!

      recurring = purchase.monthly_payment
      expect(recurring).to have_attributes(amount: 200, bucket: bucket, category: category, description: "iPhone payment")
    end

    it "keeps the monthly payment in line with changes" do
      purchase.update_plan!
      other = create(:bucket, household: household)
      purchase.update_plan!(name: "iPhone 17", monthly_amount: "150.00", bucket_id: other.id)

      expect(purchase.monthly_payment).to have_attributes(amount: 150, bucket: other, description: "iPhone 17 payment")
      expect(purchase.recurring_expenses.count).to eq(1)
    end

    it "stops the monthly payment when the monthly amount is cleared" do
      purchase.update_plan!
      recurring = purchase.monthly_payment
      purchase.update_plan!(monthly_amount: nil)

      expect(recurring.reload).not_to be_active
      expect(purchase.monthly_payment).to be_nil
    end

    it "does nothing for purchases without a monthly payment, or paid off ones" do
      outright = create(:purchase, household: household)
      outright.update_plan!(name: "E-drum kit")
      expect(outright.recurring_expenses).to be_empty

      purchase.update!(completed_at: Time.current)
      purchase.update_plan!
      expect(purchase.recurring_expenses).to be_empty
    end
  end

  describe "#complete_if_paid!" do
    it "completes once nothing is left, stopping the monthly payment and unpaid expected payments" do
      purchase.update_plan!
      pending = pay_from_bucket("200.00", status: :expected)
      purchase.update!(paid_amount: 1300)

      purchase.complete_if_paid!

      expect(purchase).to be_completed
      expect(purchase.recurring_expenses.active).to be_empty
      expect(Expense.exists?(pending.id)).to be(false)
    end

    it "does nothing while money is left or when already completed" do
      purchase.complete_if_paid!
      expect(purchase).not_to be_completed

      purchase.update!(paid_amount: 1300, completed_at: 1.day.ago)
      expect { purchase.complete_if_paid! }.not_to(change { purchase.reload.completed_at })
    end

    it "works when no month is open" do
      purchase.update!(paid_amount: 1300)
      household.current_month.update!(status: :closed)
      purchase.complete_if_paid!
      expect(purchase).to be_completed
    end
  end

  describe "payoff estimate" do
    before { purchase.update!(paid_amount: 300) }

    it "counts the monthly payments left, rounding up the last partial one" do
      expect(purchase.payments_left).to eq(5)
      expect(purchase.payments_left(extra: 150)).to eq(5)
      expect(purchase.payments_left(extra: 300)).to eq(4)
      expect(purchase.payments_left(extra: 1000)).to eq(0)
    end

    it "is unknown without a monthly payment" do
      purchase.update!(monthly_amount: nil)
      expect(purchase.payments_left).to be_nil
      expect(purchase.last_payment_month).to be_nil
    end

    it "starts counting next month, or this month while its payment is still expected" do
      expect(purchase.last_payment_month).to eq(Date.new(2027, 3, 1)) # Nov..Mar
      pay_from_bucket("200.00", status: :expected)
      expect(purchase.last_payment_month).to eq(Date.new(2027, 2, 1)) # Oct..Feb
      expect(purchase.last_payment_month(extra: 1000)).to be_nil
    end

    it "counts from the calendar when no month is open" do
      household.current_month.update!(status: :closed)
      travel_to(Date.new(2026, 12, 10)) { expect(purchase.last_payment_month).to eq(Date.new(2027, 5, 1)) }
    end
  end

  it ".active and .completed split by completion" do
    done = create(:purchase, household: household, completed_at: Time.current)
    expect(described_class.active).to include(purchase)
    expect(described_class.completed).to eq([ done ])
  end
end
