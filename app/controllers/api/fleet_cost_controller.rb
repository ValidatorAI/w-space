class Api::FleetCostController < ActionController::API
  before_action :authenticate_token!
  before_action :require_project_id

  # GET /api/fleet_cost/costs - Current costs dashboard
  def costs
    start_at = Time.parse(params[:start_at]) if params[:start_at].present?
    end_at = Time.parse(params[:end_at]) if params[:end_at].present?

    rollup = FleetCost::RollupService.compute_fleet_rollup(@project.id,
      start_at: start_at, end_at: end_at
    )

    render json: {
      status: "success",
      data: rollup
    }
  end

  # GET /api/fleet_cost/agents/:agent_id - Per-agent detail
  def agent_detail
    start_at = Time.parse(params[:start_at]) if params[:start_at].present?
    end_at = Time.parse(params[:end_at]) if params[:end_at].present?

    agent_detail = FleetCost::RollupService.agent_detail(
      params[:agent_id], @project.id,
      start_at: start_at, end_at: end_at
    )

    render json: {
      status: "success",
      data: agent_detail
    }
  end

  private

  def authenticate_token!
    expected_token = ENV["MCP_AUTH_TOKEN"].presence
    return render json: { error: "Server misconfigured" }, status: :internal_server_error unless expected_token

    provided_token = request.headers["Authorization"]&.sub(/\ABearer\s+/, "")
    return render json: { error: "Unauthorized" }, status: :unauthorized unless provided_token
    return render json: { error: "Unauthorized" }, status: :unauthorized unless ActiveSupport::SecurityUtils.secure_compare(provided_token, expected_token)
  end

  def require_project_id
    project_id = params[:project_id] || params[:project_id_in_url]
    return head :bad_request unless project_id

    @project = Project.find_by(id: project_id)
    return head :not_found unless @project
  end
end
