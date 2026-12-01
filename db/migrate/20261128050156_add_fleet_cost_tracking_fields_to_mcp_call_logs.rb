class AddFleetCostTrackingFieldsToMcpCallLogs < ActiveRecord::Migration[8.2]
  def change
    add_column :mcp_call_logs, :agent_id, :integer
    add_column :mcp_call_logs, :project_id, :integer
    add_column :mcp_call_logs, :usd_cost, :decimal, precision: 10, scale: 6, default: 0.0
    add_column :mcp_call_logs, :token_input, :integer
    add_column :mcp_call_logs, :token_output, :integer

    add_index :mcp_call_logs, :agent_id
    add_index :mcp_call_logs, :project_id
    add_index :mcp_call_logs, [:project_id, :created_at]
  end
end
