class User < ApplicationRecord
  CURRENCY_SYMBOLS = %w[€ £ $ ¥].freeze

  belongs_to :household
  has_many :refresh_tokens, dependent: :delete_all

  has_secure_password

  enum :role, { owner: 0, member: 1 }, validate: true

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :email, presence: true,
                    format: { with: URI::MailTo::EMAIL_REGEXP },
                    uniqueness: { case_sensitive: false }
  validates :password, length: { minimum: 8 }, allow_nil: true
  validates :display_name, presence: true, length: { maximum: 50 }
  validates :currency_symbol, inclusion: { in: CURRENCY_SYMBOLS }
end
