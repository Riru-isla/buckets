module Assistant
  # Opt-in record of each answered question, to review answer quality while
  # developing: the conversation sent, every tool call with its input and result,
  # and the answer. One JSON line per question in log/llm_transcripts.log.
  #
  # Only in development and only with LLM_TRANSCRIPTS=1: it holds the household's
  # financial data, which is otherwise never logged.
  class Transcript
    PATH = "log/llm_transcripts.log"
    MAX_RESULT_CHARS = 4_000

    def self.enabled?
      Rails.env.development? && ENV["LLM_TRANSCRIPTS"] == "1"
    end

    def initialize(household:, history:)
      @entry = { at: Time.current.iso8601, household_id: household.id, history: history, steps: [] }
    end

    def tool(provider, call, result)
      @entry[:steps] << { provider: provider, tool: call[:name], input: call[:input],
                          result: result[:content].truncate(MAX_RESULT_CHARS), is_error: result[:is_error] }
    end

    def answer(reply)
      return unless self.class.enabled?

      File.open(Rails.root.join(PATH), "a") { it.puts(@entry.merge(answer: reply.to_h).to_json) }
    end
  end
end
