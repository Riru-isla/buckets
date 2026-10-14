# Single error shape for the whole API:
#   { "error": { "code": "validation_failed", "message": "...", "details": { "email": ["..."] } } }
module ErrorRendering
  extend ActiveSupport::Concern

  included do
    rescue_from ActiveRecord::RecordNotFound do
      render_error(:not_found, "not_found", "Resource not found")
    end

    rescue_from ActiveRecord::RecordInvalid do |e|
      render_validation_errors(e.record)
    end

    rescue_from ActionController::ParameterMissing do |e|
      render_error(:bad_request, "parameter_missing", e.message)
    end
  end

  private

  def render_error(status, code, message, details: nil)
    body = { code: code, message: message }
    body[:details] = details if details
    render json: { error: body }, status: status
  end

  def render_rate_limited
    render_error(:too_many_requests, "rate_limited", "Too many attempts, try again later")
  end

  def render_validation_errors(record)
    render_error(:unprocessable_content, "validation_failed", record.errors.full_messages.to_sentence,
                 details: record.errors.to_hash)
  end
end
