
# llm_api_key N:1 llm
class LlmApiKey < ApplicationRecord
  belongs_to :user

  validates :uuid, presence: true, uniqueness: true
  validates :llm_type, presence: true
  validates :encrypted_api_key, presence: true

  before_create :set_uuid

  def plain_api_key
    return nil if encrypted_api_key.blank?

    decrypter = ApiKeyDecrypter.new region: ENV["AWS_REGION"]
    decrypter.decrypt(encrypted_api_key)
  end

  private

  def set_uuid
    self.uuid = SecureRandom.uuid
  end
end
