class UserController < ApplicationController
  before_action :authenticate_user!, except: [:google_auth, :google_callback]
  before_action :set_user, only: [:show, :edit, :update, :show_keys, :add_key, :update_key, :delete_key]

  # Google OAuth認証開始
  def google_auth
    redirect_to google_oauth_url, allow_other_host: true
  end

  # Google OAuth コールバック処理
  def google_callback
    code = params[:code]
    return redirect_to root_path, alert: '認証に失敗しました' unless code

    oauth_service = GoogleOauth2.new
    callback_url = url_for(controller: 'user', action: 'google_callback', only_path: false)
    token_response = oauth_service.exchange_code_for_token(code, callback_url)

    if token_response.success?
      token_data = JSON.parse(token_response.body)
      user_info = oauth_service.get_user_info(token_data['access_token'])

      if user_info
        user = find_or_create_user(user_info)
        set_user_session(user)
        redirect_to root_path, notice: 'ログインしました'
      else
        redirect_to root_path, alert: 'ユーザー情報の取得に失敗しました'
      end
    else
      redirect_to root_path, alert: '認証に失敗しました'
    end
  end

  # ログアウト
  def logout
    clear_authentication
    redirect_to root_path, notice: 'ログアウトしました'
  end

  # ユーザープロフィール表示
  def show
    @user = current_user || User.new
  end

  # ユーザープロフィール編集
  def edit
  end

  # ユーザープロフィール更新
  def update
    if @user.update(user_params)
      redirect_to user_path, notice: 'プロフ��ールを更新しました'
    else
      render :edit, status: :unprocessable_entity
    end
  end

  # API キー一覧表示
  def show_keys
    @api_keys = @user.llm_api_keys.includes(:user)
  end

  # API キー追加
  def add_key
    llm_type = params[:llm_type]
    api_key = params[:api_key]

    if llm_type.present? && api_key.present?
      begin
        @user.add_llm_apikey(llm_type, api_key)
        redirect_to show_keys_user_path, notice: 'API キーを追加しました'
      rescue => e
        redirect_to show_keys_user_path, alert: "API キーの追加に失敗しました: #{e.message}"
      end
    else
      redirect_to show_keys_user_path, alert: 'LLMタイプとAPI キーを入力してください'
    end
  end

  # API キー更新
  def update_key
    key_id = params[:key_id]
    new_api_key = params[:api_key]

    if key_id.present? && new_api_key.present?
      begin
        api_key_record = @user.llm_api_keys.find(key_id)
        encrypter = ApiKeyEncrypter.new
        api_key_record.update!(encrypted_api_key: encrypter.encrypt(new_api_key))
        redirect_to show_keys_user_path, notice: 'API キーを更新しました'
      rescue => e
        redirect_to show_keys_user_path, alert: "API キーの更新に失敗しました: #{e.message}"
      end
    else
      redirect_to show_keys_user_path, alert: 'API キーを入力してください'
    end
  end

  # API キー削除
  def delete_key
    key_id = params[:key_id]

    if key_id.present?
      begin
        @user.remove_llm_configuration(key_id)
        redirect_to show_keys_user_path, notice: 'API キーを削除しました'
      rescue => e
        redirect_to show_keys_user_path, alert: "API キーの削除に失敗しました: #{e.message}"
      end
    else
      redirect_to show_keys_user_path, alert: '削除す��API キーが指定されていません'
    end
  end

  private

  def set_user
    @user = current_user
  end

  def user_params
    params.require(:user).permit(:email)
  end

  def authenticate_user!
    unless user_signed_in?
      redirect_to auth_google_path, alert: 'ログインが必要です'
    end
  end

  def find_or_create_user(user_info)
    User.find_or_create_by(google_id: user_info['id']) do |user|
      user.email = user_info['email']
    end
  end

  def google_oauth_url
    client_id = Rails.application.credentials.dig(:google, :client_id)
    redirect_uri = url_for(controller: 'user', action: 'google_callback', only_path: false)
    scope = 'openid email profile'

    "https://accounts.google.com/o/oauth2/auth?" +
    "client_id=#{client_id}&" +
    "redirect_uri=#{CGI.escape(redirect_uri)}&" +
    "scope=#{CGI.escape(scope)}&" +
    "response_type=code&" +
    "access_type=offline"
  end
end
