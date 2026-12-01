class CreateFleetCostReceipts < ActiveRecord::Migration[8.2]
  def change
    create_table :fleet_cost_receipts do |t|
      t.string :event_type
      t.integer :agent_id
      t.integer :project_id
      t.string :tool_name
      t.integer :token_input
      t.integer :token_output
      t.decimal :usd_cost, precision: 10, scale: 6
      t.integer :duration_ms

      t.timestamps
    end

    add_index :fleet_cost_receipts, :agent_id
    add_index :fleet_cost_receipts, :project_id
    add_index :fleet_cost_receipts, [:project_id, :created_at]
    add_index :fleet_cost_receipts, :tool_name
  end
end
