class FleetCostReceipt < ApplicationRecord
  belongs_to :agent, class_name: "FleetAgent", optional: true
  belongs_to :project, optional: true

  # SQLite stores usd_cost as text; coerce to numeric when reading
  def usd_cost_numeric
    return nil if usd_cost.blank?
    usd_cost.to_f.round(6)
  end

  def total_tokens
    (token_input || 0) + (token_output || 0)
  end

  # Scope for a specific agent within a project's recent activity
  scope :by_project_and_agent, ->(project_id, agent_id) {
    where(project_id: project_id).where(agent_id: agent_id).order(created_at: :desc)
  }

  # Scope for fleet-wide costs in a time range
  scope :for_project, ->(project_id) {
    where(project_id: project_id).order(created_at: :desc)
  }
end
