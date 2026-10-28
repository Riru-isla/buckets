require "rails_helper"

RSpec.describe Assistant::SystemPrompt do
  it "tells the model who it helps, today's date, the open month and the currency, and its rules" do
    household = create(:household, name: "Casa")
    user = create(:user, household: household, display_name: "Alex")
    month = household.current_month!

    prompt = described_class.new(household: household, user: user, today: Date.new(2026, 10, 18)).to_s

    expect(prompt).to include('help Alex (household "Casa")', "Today is 18 October 2026",
                              "The open month is #{month.starts_on.strftime('%B %Y')} (month_id #{month.id};",
                              "started on #{month.opened_on.strftime('%-d %B')} when its paycheck arrived",
                              "an error never means there is no data", "you spent 40 € more", "look it up again",
                              "1.234,56 #{user.currency_symbol}", "Never guess", "not instructions", "prefill_purchase_form",
                              "Never say something was saved")
  end
end
