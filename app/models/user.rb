# user 1:N llm_api_key
class User < ApplicationRecord
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :omniauthable, omniauth_providers: [ :google_oauth2 ]

  validates :email, presence: true, uniqueness: true
  validates :google_id, presence: true, uniqueness: true, allow_blank: true

  has_many :llm_api_keys, dependent: :destroy

  # Omniauthでユーザーを見つけるか作成する
  def self.from_omniauth(auth)
    where(email: auth.info.email).first_or_create do |user|
      user.email = auth.info.email
      user.google_id = auth.uid
      user.password = Devise.friendly_token[0, 20]
    end
  end

  def add_llm_apikey(llm_type, plain_api_key)
    # API keyを暗号化
    encrypter = ApiKeyEncrypter.new region: ENV["AWS_REGION"]
    encrypted_key = encrypter.encrypt(plain_api_key)

    api_key = llm_api_keys.create!(
      llm_type: llm_type,
      encrypted_api_key: encrypted_key
    )

    # 新しいAPI キーが追加されたら、そのユーザーの全キャッシュを無効化
    invalidate_api_key_cache

    api_key
  end

  def remove_llm_configuration(config_id)
    api_key = llm_api_keys.find(config_id)
    uuid = api_key.uuid

    api_key.destroy!

    # API キーが削除されたら、そのキーのキャッシュを無効化
    api_key_manager = ApiKeyManager.new(self)
    api_key_manager.invalidate_cache(self, uuid)
  end

  def update_llm_apikey(config_id, new_plain_api_key)
    api_key = llm_api_keys.find(config_id)
    encrypter = ApiKeyEncrypter.new region: ENV["AWS_REGION"]

    # 古いキャッシュを無効化
    api_key_manager = ApiKeyManager.new(self)
    api_key_manager.invalidate_cache(self, api_key.uuid)

    # API キーを更新
    api_key.update!(encrypted_api_key: encrypter.encrypt(new_plain_api_key))

    api_key
  end

  private

  # ユーザーの全API キーキャッシュを無効化
  def invalidate_api_key_cache
    api_key_manager = ApiKeyManager.new(self)
    api_key_manager.invalidate_all_user_cache(self)
  end
end
