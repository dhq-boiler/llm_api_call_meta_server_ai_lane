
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
    llm_api_key = user.llm_api_keys.find_by(uuid: uuid)
    return nil unless llm_api_key

    llm_api_key.plain_api_key
  end
end
