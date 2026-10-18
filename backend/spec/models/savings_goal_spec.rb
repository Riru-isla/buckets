require "rails_helper"

RSpec.describe SavingsGoal do
  let(:household) { create(:household, savings_balance: 1000) }

  it { is_expected.to have_many(:savings_movements).dependent(:restrict_with_error) }
  it { is_expected.to validate_numericality_of(:amount).is_greater_than_or_equal_to(0) }
  it { is_expected.to validate_numericality_of(:target_amount).is_greater_than(0).allow_nil }

  describe "#save_setting_aside!" do
    it "sets money aside from free savings" do
      create(:savings_goal, household: household, amount: "300.00")
      goal = household.savings_goals.new(name: "BMW", amount: "700.00", target_amount: "6000.00").save_setting_aside!

      expect(goal).to be_persisted
      expect(household.free_savings).to eq(0)
    end

    it "refuses more than what is free, saving nothing" do
      create(:savings_goal, household: household, amount: "300.00")
      goal = household.savings_goals.new(name: "BMW", amount: "700.01")

      expect { goal.save_setting_aside! }
        .to raise_error(SavingsMovement::InsufficientFunds, "Your free savings are 700.00: you can add up to that to BMW")
      expect(goal).not_to be_persisted
    end

    it "lets a goal keep or lower its own money, ignoring archived goals" do
      create(:savings_goal, household: household, amount: "500.00").archive!
      goal = create(:savings_goal, household: household, amount: "900.00")

      goal.update!(name: "Renamed")
      goal.amount = 1000
      expect(goal.save_setting_aside!.reload.amount).to eq(1000)
    end

    it "validates first" do
      expect { household.savings_goals.new(name: "", amount: 1).save_setting_aside! }.to raise_error(ActiveRecord::RecordInvalid)
    end
  end

  describe "#move!" do
    let(:bmw) { create(:savings_goal, household: household, name: "BMW", amount: "300.00") }

    before { create(:savings_goal, household: household, amount: "200.00") }

    it "adds free savings to the goal, or takes money back out to free savings" do
      bmw.move!("300")
      expect(bmw.reload.amount).to eq(600)
      expect(household.free_savings).to eq(200)

      bmw.move!(BigDecimal("-124"))
      expect(bmw.reload.amount).to eq(476)
      expect(household.reload).to have_attributes(savings_balance: 1000, free_savings: 324)
    end

    it "refuses to add more than is free or take out more than the goal has" do
      expect { bmw.move!(501) }
        .to raise_error(SavingsMovement::InsufficientFunds, "Your free savings are 500.00: you can add up to that to BMW")
      expect { bmw.move!(-301) }
        .to raise_error(SavingsMovement::InsufficientFunds, "BMW has 300.00: you can take out up to that")
      expect(bmw.reload.amount).to eq(300)
    end

    it "uses the goal's latest amount, not a stale copy" do
      stale = described_class.find(bmw.id)
      bmw.move!(-300)
      expect { stale.move!(-1) }.to raise_error(SavingsMovement::InsufficientFunds, /has 0.00/)
    end
  end

  it "releases its money when archived" do
    goal = create(:savings_goal, household: household, amount: "400.00")
    goal.archive!

    expect(goal.reload).to have_attributes(amount: 0, archived?: true)
    expect(household.free_savings).to eq(1000)
    expect(household.savings_goals.active).to be_empty
  end

  it "knows what its target still needs" do
    expect(build(:savings_goal, amount: 400, target_amount: 1000).remaining).to eq(600)
    expect(build(:savings_goal, amount: 1200, target_amount: 1000).remaining).to eq(0)
    expect(build(:savings_goal, amount: 400).remaining).to be_nil
  end

  it "finds a household's active goal by id" do
    goal = create(:savings_goal, household: household)
    archived = create(:savings_goal, household: household).tap(&:archive!)

    expect(household.savings_goal_for(goal.id)).to eq(goal)
    expect(household.savings_goal_for("")).to be_nil
    expect { household.savings_goal_for(archived.id) }.to raise_error(ActiveRecord::RecordNotFound)
    expect { household.savings_goal_for(create(:savings_goal).id) }.to raise_error(ActiveRecord::RecordNotFound)
  end
end
