require "rails_helper"

RSpec.describe PurchasePayment do
  let(:household) { create(:household) }
  let(:purchase) { create(:purchase, household: household, name: "iPhone", total_amount: "1300.00") }

  def record(amount, source: :other, **options)
    described_class.record!(purchase: purchase, amount: amount, source: source, **options)
  end

  it { is_expected.to belong_to(:purchase) }
  it { is_expected.to belong_to(:savings_movement).optional }
  it { is_expected.to define_enum_for(:source).with_values(savings: 0, before_tracking: 1, other: 2) }

  it "adds the payment to what is paid" do
    record("300.00")
    expect(purchase.reload).to have_attributes(paid_amount: 300)
  end

  it "takes savings payments out of the fund, linking the movement" do
    household.update!(savings_balance: 500)
    payment = record("300.00", source: :savings, description: "Upfront payment", paid_on: Date.new(2026, 10, 2))

    expect(household.reload.savings_balance).to eq(200)
    expect(payment.savings_movement).to have_attributes(
      kind: "purchase_payment", amount: -300, description: "iPhone: Upfront payment", occurred_on: Date.new(2026, 10, 2)
    )
  end

  it "uses a description per source when none is given" do
    expect(record("1", source: :before_tracking).description).to eq("Paid before using Buckets")
    expect(record("1").description).to eq("Payment")
    household.update!(savings_balance: 10)
    expect(record("1", source: :savings).description).to eq("Paid from savings")
  end

  it "completes the purchase when it pays the rest" do
    record("1300.00", source: :before_tracking)
    expect(purchase.reload).to be_completed
  end

  it "refuses more than what is left, changing nothing" do
    record("1000.00")
    expect { record("300.01") }.to raise_error(ActiveRecord::RecordInvalid, /more than what's left to pay \(300.00\)/)
    expect(purchase.reload.paid_amount).to eq(1000)
  end

  it "refuses when savings can't cover it, changing nothing" do
    household.update!(savings_balance: 100)
    expect { record("300.00", source: :savings) }.to raise_error(SavingsMovement::InsufficientFunds)
    expect(purchase.reload.paid_amount).to eq(0)
    expect(purchase.purchase_payments).to be_empty
  end

  it "validates amount, source and date" do
    expect { record("0") }.to raise_error(ActiveRecord::RecordInvalid)
    expect { record("5", source: :lottery) }.to raise_error(ActiveRecord::RecordInvalid)
    expect { record("5", paid_on: nil) }.to raise_error(ActiveRecord::RecordInvalid)
    expect { record("5", description: "x" * 101) }.to raise_error(ActiveRecord::RecordInvalid)
  end
end
