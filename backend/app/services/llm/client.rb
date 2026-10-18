module Llm
  # Runs a task on the first provider that works, falling back to the next one
  # when a provider is unavailable or rejects the request. Every call is logged
  # in llm_calls.
  #
  #   Llm::Client.new(task: :chat, household: household).run do |provider|
  #     provider.chat(system: "...", messages: [{ role: :user, text: "Hi" }])
  #   end
  #
  # The block may call the provider several times (a tool loop). If the
  # provider fails halfway, the whole block starts again on the next provider.
  #
  # prefer: a configured provider to try first (in the task's order or not);
  # the task's providers stay behind it as fallbacks.
  class Client
    def initialize(task:, household: nil, prefer: nil)
      @task = task
      @household = household
      @prefer = prefer
    end

    def run
      providers = ordered(Config.providers_for(@task))
      raise NotConfigured, "No AI provider is configured for #{@task}" if providers.empty?

      failures = []
      providers.each do |provider|
        return yield Logged.new(provider, task: @task, household: @household)
      rescue ProviderUnavailable, RequestRejected => e
        failures << e.message
      end
      raise AllProvidersFailed, failures.join("; ")
    end

    private

    def ordered(providers)
      return providers unless @prefer

      chosen = providers.find { it.name == @prefer } || Config.provider(@prefer)
      raise UnknownProvider, "#{@prefer} is not available for #{@task}" unless chosen

      [ chosen, *providers.reject { it.name == @prefer } ]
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
