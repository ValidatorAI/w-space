module User::Bot
  extend ActiveSupport::Concern

  included do
    scope :active_bots, -> { active.where(role: :bot) }
    scope :without_bots, -> { where.not(role: :bot) }
  end

  module ClassMethods
    def create_bot!(attributes)
      attributes = attributes.to_h.with_indifferent_access
      attributes[:display_name] = attributes[:display_name].presence || attributes[:name]

      User.create!(**attributes, bot_token: generate_bot_token, role: :bot)
    end

    def authenticate_bot(bot_key)
      bot_id, provided_token = bot_key.split("-", 2)
      return nil unless bot_id.present? && provided_token.present?

      # Step 1: look up the bot record by ID only (safe — integer comparison)
      bot = active_bots.find_by(id: bot_id)
      return nil unless bot

      # Step 2: constant-time comparison prevents timing oracle attacks
      bot.bot_token&.then { |t| ActiveSupport::SecurityUtils.secure_compare(t, provided_token) } ? bot : nil
    end

    def generate_bot_token
      SecureRandom.hex(16) # 32 hex chars, ~128 bits of entropy
    end
  end

  def update_bot!(attributes)
    update!(attributes)
  end

  def bot_key
    "#{id}-#{bot_token}"
  end

  def reset_bot_key
    update! bot_token: self.class.generate_bot_token
  end
end
