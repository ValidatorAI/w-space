class CreateFleetAgents < ActiveRecord::Migration[8.2]
  def change
    create_table :fleet_agents do |t|
      t.integer :ai_profile_id
      t.string :name
      t.string :profile_key
      t.string :status, default: "active"
      t.references :project, foreign_key: true

      t.timestamps
    end

    add_index :fleet_agents, :ai_profile_id
    add_index :fleet_agents, [:ai_profile_id, :project_id], unique: true, name: "idx_fleet_agents_on_ai_profile_and_project"
    add_index :fleet_agents, :profile_key
    add_index :fleet_agents, :status
  end
end
