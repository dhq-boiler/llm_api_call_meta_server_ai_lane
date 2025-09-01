
class Api::RelayController < ApplicationController
  # 通常の認証はミドルウェアで処理済み
  skip_before_action :require_authentication

  # 内部JWT認証必須
  before_action :require_internal_jwt
  before_action :validate_request_params

  def query_api
    Rails.logger.info "Processing LLM query request for user: #{current_user&.id}"

    begin
      # ユーザーマッピング処理
      user = resolve_user_from_jwt
      return render_error('User not found or access denied', :forbidden) unless user

      # API Key Manager でキーを取得
      api_key_result = retrieve_api_key(user)
      return render_error(api_key_result[:error], api_key_result[:status]) unless api_key_result[:success]

      # Request Handler で LLM リクエストを処理
      llm_result = process_llm_request(user, api_key_result[:api_key])
      return render_error(llm_result[:error], llm_result[:status]) unless llm_result[:success]

      # 成功レスポンス
      render_success(llm_result[:response])

    rescue StandardError => e
      Rails.logger.error "Query API error: #{e.message}\n#{e.backtrace.join("\n")}"
      render_error('Internal server error', :internal_server_error)
    end
  end

  private

  def require_internal_jwt
    unless internal_jwt_auth?
      Rails.logger.warn "Non-internal JWT access attempt from IP: #{request.remote_ip}"
      render_error('Internal authentication required', :unauthorized)
      return false
    end

    # リクエストIDをログに記録（トレーサビリティ向上）
    request_id = jwt_payload&.dig('request_id')
    Rails.logger.info "Processing internal request ID: #{request_id}" if request_id
  end

  def validate_request_params
    missing_params = []
    missing_params << 'configuration_id' if params[:configuration_id].blank?
    missing_params << 'model' if params[:model].blank?
    missing_params << 'prompt' if params[:prompt].blank?

    if missing_params.any?
      render_error("Missing required parameters: #{missing_params.join(', ')}", :bad_request)
      return false
    end

    # パラメータのサニタイゼーション
    @configuration_id = params[:configuration_id].to_s.strip
    @model = params[:model].to_s.strip
    @prompt = params[:prompt].to_s.strip

    # パラメータの基本検証
    unless valid_configuration_id?(@configuration_id)
      render_error('Invalid configuration ID format', :bad_request)
      return false
    end

    if @prompt.length > 10000 # プロンプト長制限
      render_error('Prompt too long (max 10000 characters)', :bad_request)
      return false
    end
  end

  def resolve_user_from_jwt
    # 内部JWTからユーザー情報を取得
    case jwt_payload['type']
    when 'internal_system'
      # ユーザー代理リクエストの場合
      if jwt_payload['user_id'].present?
        user = User.find_by(id: jwt_payload['user_id'])
        unless user
          Rails.logger.error "User not found for ID: #{jwt_payload['user_id']}"
          return nil
        end

        # ユーザーの有効性チェック
        unless user_active?(user)
          Rails.logger.warn "Inactive user access attempt: #{user.id}"
          return nil
        end

        return user
      end

    when 'service_to_service'
      # サービス間通信の場合、特別なシステムユーザーまたはパラメータからユーザーを取得
      if params[:user_id].present?
        user = User.find_by(id: params[:user_id])
        return user if user && user_active?(user)
      end
    end

    Rails.logger.error "Could not resolve user from JWT: #{jwt_payload}"
    nil
  end

  def user_active?(user)
    # ユーザーの有効性チェック（必要に応じて実装）
    # 例: アカウント停止、削除済みユーザーの除外など
    !user.nil? && user.persisted?
  end

  def retrieve_api_key(user)
    Rails.logger.debug "Retrieving API key for user: #{user.id}, config: #{@configuration_id}"

    begin
      # ApiKeyManager を使用してキーを取得
      api_key = ApiKeyManager.retrieve_key(user, @configuration_id)

      unless api_key
        Rails.logger.warn "API key not found for user: #{user.id}, config: #{@configuration_id}"
        return {
          success: false,
          error: 'Configuration not found or access denied',
          status: :not_found
        }
      end

      # API keyの有効性チェック（必要に応じて）
      configuration = user.configurations.find_by(uuid: @configuration_id)
      unless configuration
        Rails.logger.error "Configuration record not found: #{@configuration_id}"
        return {
          success: false,
          error: 'Configuration not found',
          status: :not_found
        }
      end

      {
        success: true,
        api_key: api_key,
        llm_type: configuration.llm_type
      }

    rescue StandardError => e
      Rails.logger.error "Error retrieving API key: #{e.message}"
      {
        success: false,
        error: 'Failed to retrieve API configuration',
        status: :internal_server_error
      }
    end
  end

  def process_llm_request(user, api_key_data)
    Rails.logger.info "Processing LLM request - Model: #{@model}, LLM Type: #{api_key_data[:llm_type]}"

    begin
      # Request Handler を初期化
      handler = RequestHandler.new

      # LLMリクエストを実行
      result = handler.request(
        user: user,
        configuration_id: @configuration_id,
        model: @model,
        prompt: @prompt,
        api_key: api_key_data[:api_key],
        llm_type: api_key_data[:llm_type]
      )

      unless result[:success]
        Rails.logger.error "LLM request failed: #{result[:error]}"
        return {
          success: false,
          error: result[:error] || 'LLM request failed',
          status: result[:status] || :internal_server_error
        }
      end

      # 使用量の記録（必要に応じて）
      record_usage(user, result[:usage]) if result[:usage]

      {
        success: true,
        response: format_llm_response(result[:response])
      }

    rescue StandardError => e
      Rails.logger.error "LLM request processing error: #{e.message}"
      {
        success: false,
        error: 'Failed to process LLM request',
        status: :internal_server_error
      }
    end
  end

  def format_llm_response(response)
    # LLMレスポンスを統一フォーマットに変換
    {
      content: response[:content] || response['content'],
      usage: response[:usage] || response['usage'] || {},
      model: @model,
      timestamp: Time.current.iso8601,
      request_id: jwt_payload&.dig('request_id')
    }
  end

  def record_usage(user, usage_data)
    # 使用量の記録（ログ、データベース、監視システムなど）
    Rails.logger.info "Usage recorded for user #{user.id}: #{usage_data}"

    # 例: 使用量をデータベースに記録
    # UsageRecord.create!(
    #   user: user,
    #   model: @model,
    #   tokens_used: usage_data[:total_tokens] || 0,
    #   request_id: jwt_payload&.dig('request_id'),
    #   created_at: Time.current
    # )
  rescue StandardError => e
    Rails.logger.error "Failed to record usage: #{e.message}"
    # 使用量記録の失敗はメインの処理に影響させない
  end

  def valid_configuration_id?(config_id)
    # UUIDフォーマットの検証
    uuid_regex = /\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i
    config_id.match?(uuid_regex)
  end

  def render_success(data)
    render json: {
      success: true,
      data: data,
      timestamp: Time.current.iso8601
    }, status: :ok
  end

  def render_error(message, status = :internal_server_error)
    error_response = {
      success: false,
      error: message,
      timestamp: Time.current.iso8601
    }

    # デバッグ情報を追加（開発環境のみ）
    if Rails.env.development?
      error_response[:debug] = {
        controller: self.class.name,
        action: action_name,
        params: params.except(:prompt), # プロンプトは除外（セキュリティのため）
        jwt_payload: jwt_payload&.except('user_id', 'email') # 個人情報は除外
      }
    end

    render json: error_response, status: status
  end

  # JWTペイロードアクセスのヘルパーメソッド
  def jwt_payload
    request.env['jwt_payload']
  end

  def internal_jwt_auth?
    jwt_payload&.dig('auth_type') == 'internal_jwt'
  end
end
