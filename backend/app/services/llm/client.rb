module Llm
  # Runs a task on the first provider that works, falling back to the next one
  # when a provider is unavailable. Every call is logged in llm_calls.
  #
  #   Llm::Client.new(task: :chat, household: household).run do |provider|
  #     provider.chat(system: "...", messages: [{ role: :user, text: "Hi" }])
  #   end
  #
  # The block may call the provider several times (a tool loop). If the
  # provider fails halfway, the whole block starts again on the next provider.
  class Client
    def initialize(task:, household: nil)
      @task = task
      @household = household
    end

    def run
      providers = Config.providers_for(@task)
      raise NotConfigured, "No AI provider is configured for #{@task}" if providers.empty?

      failures = []
      providers.each do |provider|
        return yield Logged.new(provider, task: @task, household: @household)
      rescue ProviderUnavailable => e
        failures << e.message
      end
      raise AllProvidersFailed, failures.join("; ")
    end

    # Wraps a provider to log each call's metadata (never its content).
    class Logged
      delegate :name, :model, to: :@provider

      def initialize(provider, task:, household:)
        @provider = provider
        @task = task
        @household = household
      end

      def chat(**)
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        response = @provider.chat(**)
        log(started, status: :success, model: response.model,
                     input_tokens: response.input_tokens, output_tokens: response.output_tokens)
        response
      rescue Error => e
        log(started, status: :error, model: @provider.model, error: e.message.truncate(255))
        raise
      end

      private

      def log(started, **attributes)
        latency = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
        LlmCall.create!(household: @household, task: @task.to_s, provider: @provider.name, latency_ms: latency, **attributes)
      end
    end
  end
end
