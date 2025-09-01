
# llm 1:N llm_model
class LlmModel < ApplicationRecord
  belongs_to :llm
  has_many :llm_api_keys, through: :llm

  validates :name, presence: true
  validates :llm_id, presence: true
end
