
class RequestHandler
  def initialize(request_params)
    @request_params = request_params
  end

  def process(user, apikey_id, model, prompt)
    llm_api_key = user.llm_api_keys.find_by(uuid: apikey_id)
    return { error: "API key not found" } unless llm_api_key

    llm = llm_api_key.llm
    return { error: "LLM not found" } unless llm

    llm_model = llm.llm_models.find_by(name: model)
    return { error: "Model not found" } unless llm_model

    # Validate the request parameters
    validation_errors = validate_request
    return { error: validation_errors } if validation_errors.any?

    api_key_manager = ApiKeyManager.new(user)
    plain_api_key = api_key_manager.retrieve_key(user, apikey_id)

    llm_adapter = LlmAdapter.new(llm.name, plain_api_key)

    llm_adapter.call(llm_model, prompt)
  end

  def validate_request
    # validation logic
  end
end
