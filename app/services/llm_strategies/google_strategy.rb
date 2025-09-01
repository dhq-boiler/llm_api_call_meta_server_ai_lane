require "llm"

class GoogleStrategy
  def llm(api_key)
    LLM.gemini(key: api_key)
  end
end
