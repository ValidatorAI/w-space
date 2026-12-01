class AddProjectRefToFleetAgents < ActiveRecord::Migration[8.2]
  def change
    add_reference :fleet_agents, :project, foreign_key: true
    add_index :fleet_agents, [:ai_profile_id, :project_id], unique: true, name: "idx_fleet_agents_on_ai_profile_and_project"
    add_index :fleet_agents, :profile_key
    add_index :fleet_agents, :status
  end
end
