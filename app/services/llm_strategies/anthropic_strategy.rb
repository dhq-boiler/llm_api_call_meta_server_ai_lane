require "llm"

class AnthropicStrategy
  def llm(api_key)
    LLM.anthropic(key: api_key)
  end
end
