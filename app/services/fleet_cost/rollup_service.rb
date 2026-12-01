module FleetCost
  class RollupService
    # Computes fleet-wide cost rollup for a project within a time window
    # Returns a hash with fleet_total, agent breakdowns, and top spending tools
    def self.compute_fleet_rollup(project_id, start_at: nil, end_at: nil)
      receipts = FleetCostReceipt.where(project_id: project_id)
      receipts = receipts.where("created_at >= ?", start_at) if start_at
      receipts = receipts.where("created_at <= ?", end_at) if end_at

      fleet_total = receipts.sum { |r| r.usd_cost_numeric || 0 }

      # Agent breakdown
      agent_costs = receipts.where.not(agent_id: nil).group("agent_id").sum { |r| r.usd_cost_numeric || 0 }
      agent_breakdown = agent_costs.map do |agent_id, total|
        agent = FleetAgent.find_by(id: agent_id)
        {
          agent_id: agent_id,
          agent_name: agent&.name || "unknown",
          profile_key: agent&.profile_key,
          total_cost: total.round(6),
          tool_count: receipts.where(agent_id: agent_id).count,
          total_tokens: receipts.where(agent_id: agent_id).sum(&:total_tokens)
        }
      end.sort_by { |a| -a[:total_cost] }

      # Top spending tools
      top_tools = receipts.where.not(tool_name: [nil, ""]).group("tool_name")
        .sum { |r| r.usd_cost_numeric || 0 }
        .sort_by { |_, v| -v }
        .first(10)
        .map { |tool_name, total| { tool_name: tool_name, total_cost: total.round(6) } }

      # Tool usage counts
      tool_counts = receipts.group("tool_name").count

      {
        fleet_total: fleet_total.round(6),
        period_start: start_at&.iso8601,
        period_end: end_at&.iso8601,
        agent_breakdown: agent_breakdown,
        top_spending_tools: top_tools,
        tool_usage_counts: tool_counts,
        total_receipts: receipts.count,
        unique_agents: receipts.where.not(agent_id: nil).pluck(:agent_id).uniq.length
      }
    end

    # Per-agent cost detail
    def self.agent_detail(agent_id, project_id, start_at: nil, end_at: nil)
      receipts = FleetCostReceipt.where(project_id: project_id, agent_id: agent_id)
      receipts = receipts.where("created_at >= ?", start_at) if start_at
      receipts = receipts.where("created_at <= ?", end_at) if end_at

      agent = FleetAgent.find_by(id: agent_id)

      {
        agent_id: agent_id,
        agent_name: agent&.name,
        profile_key: agent&.profile_key,
        status: agent&.status,
        total_cost: receipts.sum { |r| r.usd_cost_numeric || 0 }.round(6),
        total_tokens: receipts.sum(&:total_tokens),
        tool_calls: receipts.count,
        tools: receipts.group("tool_name").sum { |r| r.usd_cost_numeric || 0 }.to_a.sort_by { |_, v| -v },
        recent_receipts: receipts.limit(20).map { |r| {
          id: r.id,
          event_type: r.event_type,
          tool_name: r.tool_name,
          cost: r.usd_cost_numeric,
          tokens: r.total_tokens,
          duration_ms: r.duration_ms,
          created_at: r.created_at.iso8601
        }}
      }
    end
  end
end
