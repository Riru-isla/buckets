module Api
  module V1
    class AssistantController < ApplicationController
      MAX_MESSAGES = 20
      MAX_LENGTH = 4_000

      rate_limit to: 20, within: 1.minute, by: -> { current_user.id }, only: :chat,
                 with: -> { render_rate_limited }

      rescue_from(Llm::NotConfigured) do
        render_error(:service_unavailable, "ai_not_configured",
                     "The assistant isn't set up yet: add an AI provider key (e.g. ANTHROPIC_API_KEY) to the backend.")
      end
      rescue_from(Llm::AllProvidersFailed) do
        render_error(:service_unavailable, "ai_unavailable", "The assistant is unavailable right now. Try again in a moment.")
      end
      rescue_from(Llm::UnknownProvider) do
        render_error(:unprocessable_content, "invalid_provider", "That AI model isn't available. Pick another one.")
      end
      rescue_from(Llm::RequestRejected) do
        render_error(:bad_gateway, "ai_request_rejected", "The assistant couldn't process that question.")
      end

      # GET /api/v1/assistant/providers
      # -> { providers: [{ name, model }] } the AI providers that can answer, in fallback order
      def providers
        render json: { providers: Llm::Config.providers_for(:chat).map { { name: it.name, model: it.model } } }
      end

      # POST /api/v1/assistant/chat
      #   { messages: [{ role: "user" | "assistant", content: "..." }, ...], provider: "claude" (optional) }
      #   messages end with the user's question; provider is asked first, the others stay as fallbacks
      # -> { reply: { text, provider, model } }
      def chat
        history = read_history
        problem = invalid_history(history)
        return render_error(:unprocessable_content, "invalid_messages", problem) if problem

        reply = ::Assistant::Chat.call(household: current_household, user: current_user, history: history,
                                       provider: params[:provider].presence&.to_s)
        render json: { reply: { text: reply.text, provider: reply.provider, model: reply.model } }
      end

      private

      def read_history
        messages = params[:messages]
        return [] unless messages.is_a?(Array)

        messages.map { it.is_a?(ActionController::Parameters) ? it.permit(:role, :content).to_h.symbolize_keys : {} }
      end

      def invalid_history(history)
        return "Send between 1 and #{MAX_MESSAGES} messages." unless history.size.between?(1, MAX_MESSAGES)
        return "Each message needs a role (user or assistant) and some text." unless history.all? { valid_message?(it) }
        return "Messages must alternate, starting and ending with the user." unless alternating?(history)

        "Messages can be at most #{MAX_LENGTH} characters." if history.any? { it[:content].length > MAX_LENGTH }
      end

      def valid_message?(message)
        %w[user assistant].include?(message[:role]) && message[:content].is_a?(String) && message[:content].strip.present?
      end

      def alternating?(history)
        history.each_with_index.all? { |message, index| message[:role] == (index.even? ? "user" : "assistant") } &&
          history.last[:role] == "user"
      end
    end
  end
end
