# frozen_string_literal: true

class AuthenticationMiddleware
  def initialize(app)
    @app = app
  end

  def call(env)
    request = ActionDispatch::Request.new(env)

    # API routes require JWT authentication
    if api_route?(request)
      auth_result = authenticate_api_request(request)

      if auth_result[:success]
        # 認証されたユーザー情報を環境変数に追加
        env["authenticated_user"] = auth_result[:user]
        env["jwt_payload"] = auth_result[:payload]
      else
        return unauthorized_response(auth_result[:error])
      end
    end

    # Continue to the next middleware/application
    @app.call(env)
  end

  def require_google_sso
    # 既存セッション/トークンの確認
    if valid_session_exists? || valid_jwt_token?
      # 追加ログイン不要 - そのまま続行
      @current_user = get_authenticated_user
    else
      # 認証が必要 - Googleログイン画面へリダイレクト
      redirect_to google_oauth_path
    end
  end

  private

  def api_route?(request)
    request.path.start_with?("/api/") ||
      request.path.start_with?("/auth/") ||
      request.headers["Content-Type"]&.include?("application/json")
  end

  def authenticate_api_request(request)
    # 内部JWT認証を試行
    internal_auth_result = verify_internal_jwt(request)
    return internal_auth_result if internal_auth_result[:success]

    # 通常のJWT認証を試行
    user_auth_result = verify_user_jwt(request)
    return user_auth_result if user_auth_result[:success]

    # どちらも失敗した場合
    {
      success: false,
      error: "Authentication required",
      status: 401
    }
  end

  # 内部システム間JWT認証
  def verify_internal_jwt(request)
    token = extract_internal_jwt_token(request)
    return { success: false, error: "No internal token" } unless token

    begin
      decoded_token = JWT.decode(token, internal_jwt_secret, true, {
        algorithm: "HS256",
        verify_iat: true,
        verify_exp: true
      })

      payload = decoded_token[0]

      # 内部JWT特有の検証
      validate_internal_jwt_payload(payload)

      # ユーザー情報を取得（内部JWTの場合）
      user = get_user_from_internal_jwt(payload)

      {
        success: true,
        user: user,
        payload: payload,
        auth_type: "internal_jwt"
      }

    rescue JWT::ExpiredSignature
      Rails.logger.warn "Internal JWT expired"
      { success: false, error: "Internal token expired", status: 401 }
    rescue JWT::InvalidSignature
      Rails.logger.error "Internal JWT signature invalid"
      { success: false, error: "Invalid internal authentication", status: 401 }
    rescue JWT::InvalidIssuerError => e
      Rails.logger.error "Internal JWT issuer invalid: #{e.message}"
      { success: false, error: "Invalid token issuer", status: 401 }
    rescue JWT::InvalidAudienceError => e
      Rails.logger.error "Internal JWT audience invalid: #{e.message}"
      { success: false, error: "Invalid token audience", status: 401 }
    rescue JWT::DecodeError => e
      Rails.logger.error "Internal JWT decode error: #{e.message}"
      { success: false, error: "Internal authentication failed", status: 401 }
    rescue StandardError => e
      Rails.logger.error "Internal JWT verification error: #{e.message}"
      { success: false, error: "Authentication error", status: 500 }
    end
  end

  # 通常のユーザーJWT認証
  def verify_user_jwt(request)
    token = extract_user_jwt_token(request)
    return { success: false, error: "No user token" } unless token

    begin
      decoded_token = JWT.decode(token, user_jwt_secret, true, {
        algorithm: "HS256",
        verify_iat: true,
        verify_exp: true
      })

      payload = decoded_token[0]

      # 通常JWTの検証
      validate_user_jwt_payload(payload)

      # ユーザー情報を取得
      user = User.find_by(id: payload["user_id"])
      return { success: false, error: "User not found", status: 404 } unless user

      # メールアドレスの一致確認
      unless user.email == payload["email"]
        return { success: false, error: "Token user mismatch", status: 401 }
      end

      {
        success: true,
        user: user,
        payload: payload,
        auth_type: "user_jwt"
      }

    rescue JWT::ExpiredSignature
      Rails.logger.warn "User JWT expired"
      { success: false, error: "Token expired", status: 401 }
    rescue JWT::DecodeError => e
      Rails.logger.error "User JWT decode error: #{e.message}"
      { success: false, error: "Invalid token", status: 401 }
    rescue StandardError => e
      Rails.logger.error "User JWT verification error: #{e.message}"
      { success: false, error: "Authentication error", status: 500 }
    end
  end

  def extract_internal_jwt_token(request)
    # 内部JWT専用ヘッダーを優先
    auth_header = request.get_header("HTTP_X_INTERNAL_AUTHORIZATION")

    if auth_header&.start_with?("Bearer ")
      return auth_header.gsub(/Bearer\s+/, "")
    end

    # フォールバック: 通常のAuthorizationヘッダーもチェック
    auth_header = request.get_header("HTTP_AUTHORIZATION")
    if auth_header&.start_with?("Bearer ")
      token = auth_header.gsub(/Bearer\s+/, "")

      # 内部JWTかどうかを判定（簡易チェック）
      begin
        payload = JWT.decode(token, internal_jwt_secret, false)[0] # 署名検証なし
        return token if payload["type"]&.include?("internal") || payload["type"]&.include?("service")
      rescue JWT::DecodeError
        # 内部JWTとして解析できない場合は nil を返す
      end
    end

    nil
  end

  def extract_user_jwt_token(request)
    auth_header = request.get_header("HTTP_AUTHORIZATION")

    if auth_header&.start_with?("Bearer ")
      token = auth_header.gsub(/Bearer\s+/, "")

      # 内部JWTではないことを確認
      begin
        payload = JWT.decode(token, user_jwt_secret, false)[0] # 署名検証なし
        return token unless payload["type"]&.include?("internal") || payload["type"]&.include?("service")
      rescue JWT::DecodeError
        # ユーザーJWTとして解析できない場合は nil を返す
      end
    end

    nil
  end

  def validate_internal_jwt_payload(payload)
    # 必須フィールドの検証
    required_fields = %w[iss aud type]
    missing_fields = required_fields.select { |field| payload[field].blank? }

    if missing_fields.any?
      raise JWT::InvalidPayload, "Missing required fields: #{missing_fields.join(', ')}"
    end

    # issuer（発行者）の検証
    expected_issuer = Rails.application.credentials.dig(:internal_jwt, :issuer) || "textae-canvas-system"
    unless payload["iss"] == expected_issuer
      raise JWT::InvalidIssuerError, "Invalid issuer: #{payload['iss']}"
    end

    # audience（受信者）の検証
    expected_audience = Rails.application.credentials.dig(:internal_jwt, :audience) || "textae-canvas-api"
    unless payload["aud"] == expected_audience
      raise JWT::InvalidAudienceError, "Invalid audience: #{payload['aud']}"
    end

    # トークンタイプの検証
    unless %w[internal_system service_to_service].include?(payload["type"])
      raise JWT::InvalidPayload, "Invalid token type: #{payload['type']}"
    end

    # サービス名の検証（必要に応じて）
    if payload["service"].present?
      allowed_services = %w[annotation_canvas llm_meta_server]
      unless allowed_services.include?(payload["service"])
        raise JWT::InvalidPayload, "Unauthorized service: #{payload['service']}"
      end
    end
  end

  def validate_user_jwt_payload(payload)
    # 必須フィールドの検証
    required_fields = %w[user_id email]
    missing_fields = required_fields.select { |field| payload[field].blank? }

    if missing_fields.any?
      raise JWT::InvalidPayload, "Missing required fields: #{missing_fields.join(', ')}"
    end
  end

  def get_user_from_internal_jwt(payload)
    case payload["type"]
    when "internal_system"
      # ユーザーIDが含まれている場合はユーザーを取得
      return User.find_by(id: payload["user_id"]) if payload["user_id"].present?
    when "service_to_service"
      # サービス間通信の場合は特別なサービスユーザーを返すか、nilを返す
      return nil
    end

    nil
  end

  def internal_jwt_secret
    Rails.application.credentials.dig(:internal_jwt, :secret) ||
      Rails.application.credentials.jwt_secret ||
      Rails.application.secret_key_base
  end

  def user_jwt_secret
    Rails.application.credentials.jwt_secret ||
      Rails.application.secret_key_base
  end

  def unauthorized_response(error_message)
    [
      401,
      { "Content-Type" => "application/json" },
      [ { error: error_message }.to_json ]
    ]
  end

  def internal_jwt_present?(request)
    request.params["internal_jwt"].present? ||
      request.headers["Authorization"]&.match?(/^Bearer .+/)
  end
end
