# The AI layer (llm_kit gem): providers from config/llm.yml, and every call's
# metadata logged in llm_calls under the household it ran for (never its content).
LlmKit.configure do |config|
  config.settings = Rails.application.config_for(:llm)
  config.on_call = ->(call) { LlmCall.record(call) }
end
