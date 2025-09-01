require "llm"
class LlmAdapter
  def initialize(llm_type, plain_api_key)
    @llm_strategy = select_strategy llm_type
    @plain_api_key = plain_api_key
  end

  def call(model, prompt)
    llm = @llm_strategy.llm

    model_id = model_id(llm, model)
    bot  = LLM::Bot.new(llm, model: model_id)
    messages = bot.chat do |_prompt|
      _prompt.user prompt
    end

    messages.map { _1.content }.join("\n")
  end

  private

  def model_id(llm, model_name)
    model = llm.models.all.find { |m| m.id == model_name }
    raise "Model not found" unless model

    model.id
  end

  def select_strategy(llm_type)
    case llm_type
    when "ollama"
      OllamaStrategy.new
    when "openai"
      OpenaiStrategy.new
    when "anthropic"
      AnthropicStrategy.new
    when "google"
      GoogleStrategy.new
    end
  end
end
