# llm_api_key N:1 llm
class LlmApiKey < ApplicationRecord
  belongs_to :user

  validates :uuid, presence: true, uniqueness: true
  validates :llm_type, presence: true
  validates :encrypted_api_key, presence: true

  before_create :set_uuid
  before_destroy :clear_related_cache
  after_destroy :log_deletion

  def plain_api_key
    return nil if encrypted_api_key.blank?

    decrypter = ApiKeyDecrypter.new region: ENV["AWS_REGION"]
    decrypter.decrypt(encrypted_api_key)
  end

  private

  def set_uuid
    self.uuid = SecureRandom.uuid
  end

  # 削除前にキャッシュをクリア
  def clear_related_cache
    begin
      ApiKeyManager.new(user).invalidate_cache(user, uuid)
      Rails.logger.info "Cleared cache for API key: User #{user_id}, UUID: #{uuid}"
    rescue => e
      Rails.logger.warn "Failed to clear cache for API key #{uuid}: #{e.message}"
      # キャッシュクリアに失敗しても削除は続行
    end
  end

  # 削除後のログ記録
  def log_deletion
    Rails.logger.info "Successfully deleted API key: User #{user_id}, LLM Type: #{llm_type}, UUID: #{uuid}"
  end
end
