module Assistant
  # Answers a question about the household's money. The model may call the
  # read-only tools a few times to look things up, then answers.
  #
  #   history: [{ role: "user" | "assistant", content: "..." }, ...], ending with the question
  #
  # Earlier turns are sent as plain text only; tool calls and their results
  # live only inside the turn that made them.
  class Chat
    MAX_TOOL_ROUNDS = 5

    # action: what the app should do with the answer, e.g. open a form prefilled
    # ({ type: "prefill", form:, path:, values: }), or nil.
    Reply = Data.define(:text, :provider, :model, :action) do
      def initialize(text:, provider:, model:, action: nil) = super
    end

    # provider: name of the provider to ask first (nil = the configured order)
    def self.call(household:, user:, history:, provider: nil)
      new(household: household, user: user, history: history, provider: provider).call
    end

    def initialize(household:, user:, history:, provider: nil)
      @household = household
      @provider = provider
      @system = SystemPrompt.new(household: household, user: user).to_s
      @tools = Tools.new(household)
      @history = history.map { { role: it[:role].to_sym, text: it[:content] } }
      @transcript = Transcript.new(household: household, history: history)
    end

    def call
      reply = Llm::Client.new(task: :chat, household: @household, prefer: @provider).run { |provider| answer(provider) }
      @transcript.answer(reply)
      reply
    end

    private

    def answer(provider)
      @action = nil # a fallback provider starts the question over
      conversation = @history.dup
      rounds = 0
      loop do
        allow_tools = rounds < MAX_TOOL_ROUNDS
        response = provider.chat(system: @system, messages: conversation, tools: @tools.definitions, allow_tools: allow_tools)
        if response.tool_calls.empty? || !allow_tools
          return Reply.new(text: reply_text(response), provider: provider.name, model: response.model, action: @action)
        end

        conversation << { role: :assistant, text: response.text, tool_calls: response.tool_calls, native: response.native }
        conversation << { role: :tool_results, results: response.tool_calls.map { run_tool(provider, it) } }
        rounds += 1
      end
    end

    def run_tool(provider, call)
      result = @tools.call(call[:name], call[:input])
      @transcript.tool(provider.name, call, result)
      @action = result[:action] if result[:action] # the latest prefill wins
      result.except(:action).merge(id: call[:id])
    end

    def reply_text(response)
      return "I can't help with that request." if response.stop == :refusal
      return response.text if response.text.present?

      "Sorry, I couldn't put an answer together. Could you ask in a different way?"
    end
  end
end
