class ApiKeyManager
  def initialize(user)
    @user = user
  end

  def generate_key
    key = SecureRandom.hex(20)
    @user.update(api_key: key)
    key
  end

  def revoke_key
    @user.update(api_key: nil)
  end

  def retrieve_key(user, uuid)
    # キャッシュキーを生成（ユーザーID、UUID、LLM API Keyの更新日時を含める）
    llm_api_key = user.llm_api_keys.find_by(uuid: uuid)
    return nil unless llm_api_key

    cache_key = "api_key:#{user.id}:#{uuid}:#{llm_api_key.updated_at.to_i}"

    # キャッシュから取得を試行、なければ復号化して保存
    Rails.cache.fetch(cache_key, expires_in: 1.hour) do
      Rails.logger.info "Decrypting API key for user #{user.id}, UUID: #{uuid}"
      llm_api_key.plain_api_key
    end
  end

  # API キーが更新された際にキャッシュを無効化するメソッド
  def invalidate_cache(user, uuid)
    # パターンマッチングでキャッシュを削除
    cache_pattern = "api_key:#{user.id}:#{uuid}:*"
    Rails.cache.delete_matched(cache_pattern)
  end

  # ユーザーの全API キーキャッシュを無効化
  def invalidate_all_user_cache(user)
    cache_pattern = "api_key:#{user.id}:*"
    Rails.cache.delete_matched(cache_pattern)
  end
end
