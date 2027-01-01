# During asset precompilation (Docker build) Rails boots without OIDC env vars.
# OmniAuth middleware is not needed at that stage so we skip it entirely.
unless ENV["SECRET_KEY_BASE_DUMMY"]
  oidc_issuer        = Rails.env.local? ? ENV.fetch("OIDC_ISSUER", "http://localhost:8080/oidc")                 : ENV.fetch("OIDC_ISSUER")
  oidc_client_id     = Rails.env.local? ? ENV.fetch("OIDC_CLIENT_ID", "dev-client-id")                          : ENV.fetch("OIDC_CLIENT_ID")
  oidc_client_secret = Rails.env.local? ? ENV.fetch("OIDC_CLIENT_SECRET", "dev-client-secret")                  : ENV.fetch("OIDC_CLIENT_SECRET")
  oidc_redirect_uri  = Rails.env.local? ? ENV.fetch("OIDC_REDIRECT_URI", "http://localhost:3000/auth/oidc/callback") : ENV.fetch("OIDC_REDIRECT_URI")

  # The default issuer is the Imposter stub (bin/oidc_stub), which serves
  # plain HTTP. openid_connect always fetches discovery over HTTPS, so allow
  # HTTP for a local issuer in development only. spec/rails_helper.rb does
  # the same for the real_oidc tier; production always uses HTTPS.
  if Rails.env.development? && URI(oidc_issuer).then { |uri| uri.scheme == "http" && %w[localhost 127.0.0.1].include?(uri.host) }
    require "swd"
    SWD.url_builder = URI::HTTP
  end

  Rails.application.config.middleware.use OmniAuth::Builder do
    provider :openid_connect, {
      name: :oidc,
      discovery: true,
      issuer: oidc_issuer,
      scope: %i[openid email profile],
      response_type: :code,
      pkce: true,
      client_options: {
        identifier: oidc_client_id,
        secret: oidc_client_secret,
        redirect_uri: oidc_redirect_uri
      }
    }
  end

  OmniAuth.config.allowed_request_methods = %i[post]
end
