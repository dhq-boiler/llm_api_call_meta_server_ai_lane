# user 1:N llm_api_key
class User < ApplicationRecord
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable
  # Include default devise modules. Others available are:
  # :confirmable, :lockable, :timeoutable, :trackable and :omniauthable
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :omniauthable, omniauth_providers: [:google_oauth2]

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
    encrypter = ApiKeyEncrypter.new
    encrypted_key = encrypter.encrypt(plain_api_key)

    llm_api_keys.create!(
      llm_type: llm_type,
      encrypted_api_key: encrypted_key
    )
  end

  def remove_llm_configuration(config_id)
    llm_api_keys.find(config_id).destroy!
  end
end
