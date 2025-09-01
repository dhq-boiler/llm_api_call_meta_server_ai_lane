class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  protected

  def current_user
    @current_user ||= get_authenticated_user
  end
  helper_method :current_user

  def user_signed_in?
    current_user.present?
  end
  helper_method :user_signed_in?

  private

  # セッションが有効かチェック
  def valid_session_exists?
    session[:user_id].present? &&
      session[:expires_at].present? &&
      Time.current < Time.zone.parse(session[:expires_at])
  end

  # JWTトークンが有効かチェック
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

  # 認証されたユーザーを取得
  def get_authenticated_user
    # 1. セッションから確認
    if valid_session_exists?
      return User.find_by(id: session[:user_id])
    end

    # 2. JWTトークンから確認
    token = request.headers["Authorization"]&.gsub(/Bearer\s+/, "")
    if token.present? && valid_jwt_token?(token)
      begin
        decoded_token = JWT.decode(token, jwt_secret, true, { algorithm: "HS256" })
        payload = decoded_token[0]
        user = User.find_by(id: payload["user_id"])

        if user&.email == payload["email"]
          # セッションも更新
          session[:user_id] = user.id
          session[:expires_at] = 1.hour.from_now.to_s
          return user
        end
      rescue => e
        Rails.logger.error "user.rb authentication error: #{e.message}"
      end
    end

    nil
  end

  # ログインを要求
  def require_authentication
    unless user_signed_in?
      if request.xhr? || request.format == :json
        render json: { error: "Authentication required" }, status: :unauthorized
      else
        redirect_to auth_google_path, alert: "ログインが必要です。"
      end
    end
  end

  # JWTシークレット取得
  def jwt_secret
    Rails.application.credentials.jwt_secret || "your-secret-key"
  end

  # JWTトークンを生成
  def generate_jwt_token(user)
    payload = {
      user_id: user.id,
      email: user.email,
      iat: Time.current.to_i,
      exp: 24.hours.from_now.to_i
    }
    JWT.encode(payload, jwt_secret, "HS256")
  end

  # セッションを設定
  def set_user_session(user)
    session[:user_id] = user.id
    session[:expires_at] = 1.hour.from_now.to_s
  end

  # セッション・トークンをクリア
  def clear_authentication
    session.delete(:user_id)
    session.delete(:expires_at)
    @current_user = nil
  end
end
