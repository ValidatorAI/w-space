class AddIndicesToFleetTables < ActiveRecord::Migration[8.2]
  def change
    add_index :fleet_cost_receipts, :agent_id, name: "idx_fleet_cost_receipts_on_agent_id"
    add_index :fleet_cost_receipts, :project_id, name: "idx_fleet_cost_receipts_on_project_id"
    add_index :fleet_cost_receipts, [:project_id, :created_at], name: "idx_fleet_cost_receipts_on_project_and_created"
    add_index :fleet_cost_receipts, :tool_name, name: "idx_fleet_cost_receipts_on_tool_name"
  end
end
