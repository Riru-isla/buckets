module Llm
  # Reads config/llm.yml: which providers exist and which ones each task tries, in order.
  module Config
    ADAPTERS = {
      "anthropic" => "Llm::Providers::Anthropic",
      "openai_compatible" => "Llm::Providers::OpenaiCompatible"
    }.freeze

    module_function

    # Configured providers for a task, in fallback order.
    def providers_for(task)
      names = settings.dig(:tasks, task.to_sym, :providers).to_s.split(",").map(&:strip)
      names.filter_map { |name| provider(name) }
    end

    # Every configured provider that can be picked for a task: its fallback
    # order first, then the other configured providers.
    def choices_for(task)
      chain = providers_for(task)
      others = settings[:providers].keys.map(&:to_s) - chain.map(&:name)
      chain + others.filter_map { provider(it) }
    end

    # The provider called `name`, or nil when it is missing or not configured.
    def provider(name)
      options = settings.dig(:providers, name.to_sym)
      return unless options && configured?(options)

      ADAPTERS.fetch(options[:adapter].to_s).constantize.new(name: name, **options.except(:adapter, :requires_key))
    end

    def configured?(options)
      options[:model].present? && (options[:requires_key] == false || options[:api_key].present?)
    end

    def settings
      Rails.application.config_for(:llm)
    end
  end
end
