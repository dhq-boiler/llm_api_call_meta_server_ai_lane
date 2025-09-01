require "llm"
class OllamaStrategy
  def llm(api_key)
    LLM.ollama(key: api_key)
  end
end
