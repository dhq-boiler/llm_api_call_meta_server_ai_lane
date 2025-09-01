class ApiKeyDecrypter
  def initialize(region: "ap-northeast-1")
    @aws_kms_client = Aws::KMS::Client.new region: region,
                                           credentials: Aws::Credentials.new(ENV["AWS_ACCESS_KEY_ID"] || Rails.application.credentials.dig(:aws, :access_key_id),
                                                                             ENV["AWS_SECRET_ACCESS_KEY"] || Rails.application.credentials.dig(:aws, :secret_access))
  end

  def decrypt(encrypted_api_key)
    decoded_ciphertext = Base64.decode64(encrypted_api_key)
    resp = @aws_kms_client.decrypt(ciphertext_blob: decoded_ciphertext)
    resp.plaintext
  end
end
