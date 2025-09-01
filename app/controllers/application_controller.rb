class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Devise authentication
  before_action :authenticate_user!
  before_action :configure_permitted_parameters, if: :devise_controller?

  protected

  # Deviseのpermitted parametersを設定
  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: [ :google_id ])
    devise_parameter_sanitizer.permit(:account_update, keys: [ :google_id ])
  end

  # Deviseのヘルパーメソッドを使用
  def current_user
    super
  end

  def user_signed_in?
    super
  end

  private

  # セッションが有効かチェッ���（従来のJWT認証用 - 必要に応じて保持）
  def valid_session_exists?
    session[:user_id].present? &&
      session[:expires_at].present? &&
      Time.current < Time.zone.parse(session[:expires_at])
  end

  # JWTトークンが有効かチェック（API用）
  def valid_jwt_token?(token = nil)
    token ||= request.headers["Authorization"]&.gsub(/Bearer\s+/, "")
    return false if token.blank?

    begin
      decoded_token = JWT.decode(token, jwt_secret, true, { algorithm: "HS256" })
      payload = decoded_token[0]

      # トークンの有効期限をチェック
      return false if payload["exp"].blank? || Time.at(payload["exp"]) < Time.now

      # 必要な情報が含まれているかチェック
      payload["user_id"].present? && payload["email"].present?
    rescue JWT::DecodeError, JWT::ExpiredSignature, JWT::InvalidIssuerError, JWT::InvalidIatError
      false
    rescue => e
      Rails.logger.error "JWT validation error: #{e.message}"
      false
    end
  end

  # JWTシークレット取得
  def jwt_secret
    Rails.application.credentials.jwt_secret || "your-secret-key"
  end

  # JWTトークンを生成（API用）
  def generate_jwt_token(user)
    payload = {
      user_id: user.id,
      email: user.email,
      iat: Time.current.to_i,
      exp: 24.hours.from_now.to_i
    }
    JWT.encode(payload, jwt_secret, "HS256")
  end
end
