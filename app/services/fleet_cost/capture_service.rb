module FleetCost
  class CaptureService
    # Called after an MCP tool call completes, to record cost metadata
    # into both McpCallLog and FleetCostReceipt records
    def self.record(tool_name:, params: {}, result:, duration_ms:, agent_id: nil, project_id: nil, jsonrpc_id: nil)
      # Parse token costs from params/result if available
      token_input = extract_tokens(params, type: "input")
      token_output = extract_tokens(result, type: "output")

      # Compute USD cost from usage (default to 0 until pricing model is set)
      usd_cost = compute_usd_cost(token_input, token_output)

      # Record in FleetCostReceipt (non-blocking — failures logged but don't interrupt MCP)
      begin
        FleetCostReceipt.create(
          event_type: "tool_call",
          agent_id: agent_id,
          project_id: project_id,
          tool_name: tool_name.to_s,
          token_input: token_input,
          token_output: token_output,
          usd_cost: usd_cost.to_s,
          duration_ms: duration_ms
        )
      rescue => e
        Rails.logger.warn("[FleetCost::CaptureService] Failed creating FleetCostReceipt: #{e.message}")
      end

      # Update the corresponding McpCallLog with cost fields if jsonrpc_id provided
      update_mcp_call_log_costs(jsonrpc_id, agent_id, project_id, usd_cost, token_input, token_output) if jsonrpc_id
    end

    private

    def self.extract_tokens(data, type:)
      return nil unless data.is_a?(Hash) || data.is_a?(String)

      # Try JSON parsing of string data
      text = data.is_a?(String) ? data : data.to_json rescue data.to_s

      case type
      when "input"
        match = text.match(/"token_count":\s*(\d+)/)
        match ? match[1].to_i : nil
      when "output"
        match = text.match(/result_size:\s*(\d+)/)
        match ? match[1].to_i : nil
      else
        nil
      end
    end

    def self.compute_usd_cost(token_input, token_output)
      # Default: no cost assigned until per-token pricing is configured
      # SQLite stores as text; round to 6 decimal places
      0.0
    end

    def self.update_mcp_call_log_costs(jsonrpc_id, agent_id, project_id, usd_cost, token_input, token_output)
      log = McpCallLog.where(jsonrpc_id: jsonrpc_id).last
      return unless log

      log.agent_id = agent_id
      log.project_id = project_id
      log.usd_cost = usd_cost.to_s
      log.token_input = token_input
      log.token_output = token_output
      log.save
    rescue ActiveRecord::StatementInvalid, NoMethodError => e
      Rails.logger.warn("[FleetCost::CaptureService] Failed updating McpCallLog: #{e.message}")
    end
  end
end
