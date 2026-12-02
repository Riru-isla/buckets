# Scripted AI providers for specs (LlmKit::Testing::FakeProvider) and the
# llm_response / tool_call helpers. Tests never call a real model.
require "llm_kit/testing"

RSpec.configure do |config|
  config.include LlmKit::Testing::Helpers
end
