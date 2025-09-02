class User < ApplicationRecord
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :omniauthable, omniauth_providers: [:google_oauth2]

  has_many :llm_api_keys, dependent: :destroy

  validates :email, presence: true, uniqueness: true

  # OmniAuth用のメソッド
  def self.from_omniauth(auth)
    where(email: auth.info.email).first_or_create do |user|
      user.email = auth.info.email
      user.name = auth.info.name
      user.provider = auth.provider
      user.uid = auth.uid
      user.password = Devise.friendly_token[0, 20]
    end
  end

  # APIキー追加
  def add_llm_apikey(llm_type, api_key)
    # 既存のAPIキーチェック
    existing_key = llm_api_keys.find_by(llm_type: llm_type)
    if existing_key
      raise StandardError, "#{llm_type.upcase}のAPIキーは既に登録されています"
    end

    # 新しいAPIキーを暗号化して保存
    encrypted_key = ApiKeyEncrypter.new.encrypt(api_key)

    llm_api_keys.create!(
      llm_type: llm_type,
      encrypted_api_key: encrypted_key
    )
  end

  # APIキー更新
  def update_llm_apikey(key_id, new_api_key)
    llm_api_key = llm_api_keys.find(key_id)
    encrypted_key = ApiKeyEncrypter.new.encrypt(new_api_key)

    llm_api_key.update!(encrypted_api_key: encrypted_key)
  end

  # APIキー削除（安全な削除）
  def remove_llm_apikey(key_id)
    llm_api_key = llm_api_keys.find_by(id: key_id)

    unless llm_api_key
      raise ActiveRecord::RecordNotFound, "指定されたAPIキーが見つかりません"
    end

    # トランザクション内で削除
    ActiveRecord::Base.transaction do
      # 関連データのクリーンアップ
      cleanup_related_data(llm_api_key)

      # APIキー削除
      llm_api_key.destroy!

      Rails.logger.info "User #{id} successfully removed API key #{llm_api_key.uuid}"
    end

    llm_api_key
  end

  # APIキー強制削除（バッチ処理用）
  def force_remove_llm_apikey(key_id)
    llm_api_key = llm_api_keys.find_by(id: key_id)
    return false unless llm_api_key

    begin
      llm_api_key.destroy!
      Rails.logger.info "Force removed API key #{llm_api_key.uuid} for user #{id}"
      true
    rescue => e
      Rails.logger.error "Failed to force remove API key: #{e.message}"
      false
    end
  end

  private

  # 関連データのクリーンアップ
  def cleanup_related_data(llm_api_key)
    # キャッシュの無効化
    ApiKeyManager.new(self).invalidate_cache(self, llm_api_key.uuid)

    # 他に関連データがあれば、ここで処理
    # 例: ログの削除、統計データの更新など
  end
end
