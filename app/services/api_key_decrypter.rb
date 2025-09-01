
class ApiKeyDecrypter
  def initialize(region: "ap-northeast-1")
    @aws_kms_client = Aws::KMS::Client.new(region: region)
  end

  def decrypt(encrypted_api_key)
    decoded_ciphertext = Base64.decode64(encrypted_api_key)
    resp = @aws_kms_client.decrypt(ciphertext_blob: decoded_ciphertext)
    resp.plaintext
  end
end
