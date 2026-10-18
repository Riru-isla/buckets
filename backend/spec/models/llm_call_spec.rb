require "rails_helper"

RSpec.describe LlmCall do
  it { is_expected.to belong_to(:household).optional }
  it { is_expected.to define_enum_for(:status).with_values(success: 0, error: 1) }
  it { is_expected.to validate_presence_of(:task) }
  it { is_expected.to validate_presence_of(:provider) }
  it { is_expected.to validate_presence_of(:latency_ms) }
  it { is_expected.to validate_length_of(:error).is_at_most(255) }
end
