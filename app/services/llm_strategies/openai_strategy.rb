require "llm"

class OpenaiStrategy
  def llm(api_key)
    LLM.openai(key: api_key)
  end
end
