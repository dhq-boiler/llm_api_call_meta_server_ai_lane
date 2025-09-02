class UserController < ApplicationController
  # DeviseのApplicationControllerで既にauthenticate_user!が設定されているため、不要なbefore_actionを削除
  before_action :set_user, only: [ :show, :edit, :update, :show_keys, :add_key, :update_key, :delete_key ]

  # ユーザープロフィール表示
  def show
    @user = current_user
  end

  # ユーザープロフィール編集
  def edit
  end

  # ユーザープロフィール更新
  def update
    if @user.update(user_params)
      redirect_to user_profile_path, notice: "プロフィールを更新しました"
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
        redirect_to show_keys_user_path, notice: "API キーを追加しました"
      rescue => e
        redirect_to show_keys_user_path, alert: "API キーの追加に失敗しました: #{e.message}"
      end
    else
      redirect_to show_keys_user_path, alert: "LLMタイプとAPI キーを入力してください"
    end
  end

  # API キー更新
  def update_key
    key_id = params[:key_id]
    new_api_key = params[:api_key]

    if key_id.present? && new_api_key.present?
      begin
        @user.update_llm_apikey(key_id, new_api_key)
        redirect_to show_keys_user_path, notice: "API キーを更新しました"
      rescue => e
        redirect_to show_keys_user_path, alert: "API キーの更新に失敗しました: #{e.message}"
      end
    else
      redirect_to show_keys_user_path, alert: "API キーを入力してください"
    end
  end

  # API キー削除
  def delete_key
    key_id = params[:key_id]

    # パラメータの検証
    if key_id.blank?
      redirect_to show_keys_user_path, alert: "削除するAPI キーが指定されていません"
      return
    end

    begin
      # Userモデルの安全な削除メソッドを使用
      deleted_key = @user.remove_llm_apikey(key_id)

      redirect_to show_keys_user_path, notice: "#{deleted_key.llm_type.upcase} API キーを削除しました"

    rescue ActiveRecord::RecordNotFound => e
      Rails.logger.warn "API key not found for deletion: User #{@user.id}, Key ID: #{key_id}"
      redirect_to show_keys_user_path, alert: "指定されたAPI キーが見つかりません"

    rescue ActiveRecord::RecordNotDestroyed => e
      Rails.logger.error "Failed to destroy API key: #{e.message}"
      redirect_to show_keys_user_path, alert: "API キーの削除に失敗しました"

    rescue => e
      Rails.logger.error "API Key deletion failed: User #{@user.id}, Key ID: #{key_id}, Error: #{e.message}"
      Rails.logger.error e.backtrace.join("\n")
      redirect_to show_keys_user_path, alert: "API キーの削除中にエラーが発生しました: #{e.message}"
    end
  end

  private

  def set_user
    @user = current_user
  end

  def user_params
    params.require(:user).permit(:email)
  end
end
