
# user 1:N llm_api_key
class User < ApplicationRecord
  validates :email, presence: true, uniqueness: true
  validates :google_id, presence: true, uniqueness: true

  has_many :llm_api_keys, dependent: :destroy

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
