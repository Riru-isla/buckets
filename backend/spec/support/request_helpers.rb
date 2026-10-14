module RequestHelpers
  def auth_headers(user)
    { "Authorization" => "Bearer #{Auth::AccessToken.encode(user)}" }
  end

  def json
    response.parsed_body
  end
end

RSpec.configure do |config|
  config.include RequestHelpers, type: :request
end
