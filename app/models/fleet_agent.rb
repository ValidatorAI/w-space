class FleetAgent < ApplicationRecord
  belongs_to :ai_profile, optional: true
  belongs_to :project, optional: true
  has_many :cost_receipts, class_name: "FleetCostReceipt", foreign_key: :agent_id, dependent: :destroy

  validates :profile_key, presence: true
  validates :name, presence: true
  validates :status, inclusion: { in: %w[active inactive suspended] }

  # Look up fleet agent by profile key and project
  def self.for_profile(profile_key, project:)
    where(profile_key: profile_key, project_id: project&.id).first
  end

  # Get total cost for this agent across all receipts
  def total_cost
    cost_receipts.sum { |r| r.usd_cost_numeric || 0 }
  end

  # Get total token count for this agent
  def total_tokens
    cost_receipts.sum(&:total_tokens)
  end

  # Get top spending tool names for this agent
  def top_tools(limit: 5)
    cost_receipts.where(agent_id: id)
      .group("tool_name")
      .order("SUM(CAST(usd_cost AS REAL)) DESC")
      .limit(limit)
      .pluck("tool_name")
  end
end
