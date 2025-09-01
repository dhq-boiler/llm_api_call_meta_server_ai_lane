# frozen_string_literal: true

require "net/http"
require "uri"
require "json"

class GoogleOauth2
  include HTTParty

  GOOGLE_OAUTH_URL = "https://oauth2.googleapis.com/token"
  GOOGLE_USER_INFO_URL = "https://www.googleapis.com/oauth2/v2/userinfo"
  GOOGLE_CERTS_URL = "https://www.googleapis.com/oauth2/v3/certs"

  def initialize
    @client_id = Rails.application.credentials.dig(:google, :client_id)
    @client_secret = Rails.application.credentials.dig(:google, :client_secret)
  end

  # Exchange authorization code for access token
  def exchange_code_for_token(authorization_code, redirect_uri)
    HTTParty.post(
      GOOGLE_OAUTH_URL,
      body: {
        code: authorization_code,
        client_id: @client_id,
        client_secret: @client_secret,
        redirect_uri: redirect_uri,
        grant_type: "authorization_code"
      },
      headers: {
        "Content-Type" => "application/x-www-form-urlencoded"
      }
    )
  end

  # Verify JWT token
  def verify_token(jwt_token)
    begin
      # Decode JWT token with signature verification
      decoded_token = JWT.decode(
        jwt_token,
        nil,
        true,
        {
          algorithms: [ "RS256" ],
          iss: "https://accounts.google.com",
          aud: @client_id,
          verify_iss: true,
          verify_aud: true,
          verify_exp: true
        }
      ) do |header|
        # Get Google public key to verify signature
        get_google_public_key(header["kid"])
      end

      payload = decoded_token.first

      # Additional verification
      return false unless payload["iss"] == "https://accounts.google.com"
      return false unless payload["aud"] == @client_id
      return false unless payload["exp"] > Time.now.to_i

      true
    rescue JWT::DecodeError, JWT::ExpiredSignature, JWT::InvalidIssuerError => e
      Rails.logger.error "JWT verification failed: #{e.message}"
      false
    end
  end

  # Get user information
  def get_user_info(access_token)
    response = HTTParty.get(
      GOOGLE_USER_INFO_URL,
      headers: {
        "Authorization" => "Bearer #{access_token}"
      }
    )

    if response.success?
      JSON.parse(response.body)
    else
      nil
    end
  end

  private

  # Get Google public key
  def get_google_public_key(kid)
    certs_response = HTTParty.get(GOOGLE_CERTS_URL)
    certs = JSON.parse(certs_response.body)

    cert = certs["keys"].find { |key| key["kid"] == kid }
    return nil unless cert

    # Generate OpenSSL::PKey::RSA object from JWK
    jwk = JWT::JWK.import(cert)
    jwk.keypair
  end
end
