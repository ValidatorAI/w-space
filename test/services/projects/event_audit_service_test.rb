# frozen_string_literal: true

require "test_helper"

class Projects::EventAuditServiceTest < ActiveSupport::TestCase
  setup do
    @active_project = Project.create!(
      name: "Active Audit Project",
      path: "/tmp/active-audit-#{SecureRandom.hex(6)}"
    )
    @active_project.ensure_project_room!

    @archived_project = Project.create!(
      name: "Archived Audit Project",
      path: "/tmp/archived-audit-#{SecureRandom.hex(6)}"
    )
    archived_room = @archived_project.ensure_project_room!
    archived_room.archive!

    @project_without_events = Project.create!(
      name: "Quiet Audit Project",
      path: "/tmp/quiet-audit-#{SecureRandom.hex(6)}"
    )
    @project_without_events.ensure_project_room!
  end

  test "audits active projects and logs events within the interval" do
    event = OutputEvent.create!(
      event_type: "project_updated",
      event_id: @active_project.id,
      event_data: {
        "target_type" => "Project",
        "changed_fields" => [ "name" ],
        "actor" => { "username" => "admin" }
      },
      created_at: 2.hours.ago
    )

    io = StringIO.new
    result = Projects::EventAuditService.call(interval_hours: 24, output: io, dispatch: false)

    assert_equal 24.0, result[:interval_hours]
    assert_equal 1, result[:projects_with_events_count]
    assert_equal @active_project.id, result[:projects].first[:project_id]
    assert_equal 1, result[:projects].first[:events_count]

    output_str = io.string
    assert_includes output_str, "[ProjectEventAudit] Active project(s) to inspect"
    assert_includes output_str, "[ProjectEventAudit] Active Project 'Active Audit Project'"
    assert_includes output_str, "Event: project_updated"
    assert_includes output_str, "Actor: admin"
    assert_not_includes output_str, "[ProjectEventAudit] Active Project 'Quiet Audit Project'"
    assert_not_includes output_str, "Archived Audit Project"
  end

  test "ignores events outside the interval window" do
    OutputEvent.create!(
      event_type: "project_updated",
      event_id: @active_project.id,
      event_data: { "target_type" => "Project" },
      created_at: 30.hours.ago
    )

    io = StringIO.new
    result = Projects::EventAuditService.call(interval_hours: 24, output: io, dispatch: false)

    assert_equal 0, result[:projects_with_events_count]
    assert_empty result[:projects]
    assert_not_includes io.string, "Event: project_updated"
  end

  test "excludes archived projects even if they have events in interval" do
    OutputEvent.create!(
      event_type: "project_updated",
      event_id: @archived_project.id,
      event_data: { "target_type" => "Project" },
      created_at: 1.hour.ago
    )

    io = StringIO.new
    result = Projects::EventAuditService.call(interval_hours: 24, output: io, dispatch: false)

    assert_equal 0, result[:projects_with_events_count]
    assert_empty result[:projects]
    assert_not_includes io.string, "Archived Audit Project"
  end

  test "captures events related to project rooms including messages and approvals" do
    project_room = @active_project.project_room
    user = users(:david)

    # 1. Message created event
    OutputEvent.create!(
      event_type: "message_created",
      event_id: 101,
      event_data: {
        "target_type" => "Message",
        "room_id" => project_room.id,
        "content" => "Hey team, project update!",
        "actor" => { "username" => user.name }
      },
      created_at: 30.minutes.ago
    )

    # 2. Decision approved event
    OutputEvent.create!(
      event_type: "decision_approved",
      event_id: 202,
      event_data: {
        "target_type" => "ApprovalRequest",
        "room_id" => project_room.id,
        "content" => "Approve release branch",
        "status" => "approved",
        "actor" => { "username" => user.name }
      },
      created_at: 15.minutes.ago
    )

    io = StringIO.new
    result = Projects::EventAuditService.call(interval_hours: 24, output: io, dispatch: false)

    assert_equal 1, result[:projects_with_events_count]
    assert_equal 2, result[:projects].first[:events_count]
    assert_includes io.string, "Event: message_created"
    assert_includes io.string, "Hey team, project update!"
    assert_includes io.string, "Event: decision_approved"
    assert_includes io.string, "Approve release branch"
  end

  test "reads interval from environment variable when not explicitly passed" do
    with_env("PROJECT_EVENT_CRON_INTERVAL_HOURS" => "6") do
      service = Projects::EventAuditService.new
      assert_equal 6.0, service.interval_hours
    end
  end

  test "enabled? checks ENABLE_PROJECT_EVENT_CRON" do
    with_env("ENABLE_PROJECT_EVENT_CRON" => "false") do
      assert_not Projects::EventAuditService.enabled?
    end

    with_env("ENABLE_PROJECT_EVENT_CRON" => "true") do
      assert Projects::EventAuditService.enabled?
    end
  end

  test "call skips execution when disabled unless force is true" do
    OutputEvent.create!(
      event_type: "project_updated",
      event_id: @active_project.id,
      event_data: { "target_type" => "Project" },
      created_at: 1.hour.ago
    )

    with_env("ENABLE_PROJECT_EVENT_CRON" => "false") do
      io = StringIO.new
      result = Projects::EventAuditService.call(interval_hours: 24, output: io)
      assert_equal false, result[:enabled]
      assert_equal 0, result[:projects_with_events_count]
      assert_includes io.string, "disabled"

      # With force: true
      io2 = StringIO.new
      result2 = Projects::EventAuditService.call(interval_hours: 24, output: io2, force: true, dispatch: false)
      assert_equal 1, result2[:projects_with_events_count]
      assert_includes io2.string, "Active Audit Project"
    end
  end

  test "recheck_prompt reads from RECHECK_PROMPT and recheck_prompt environment variables" do
    with_env("RECHECK_PROMPT" => "Audit and recheck project status", "recheck_prompt" => nil) do
      assert_equal "Audit and recheck project status", Projects::EventAuditService.recheck_prompt
    end

    with_env("RECHECK_PROMPT" => nil, "recheck_prompt" => "Audit from lowercase env var") do
      assert_equal "Audit from lowercase env var", Projects::EventAuditService.recheck_prompt
    end
  end

  test "call includes recheck_prompt in result" do
    OutputEvent.create!(
      event_type: "project_updated",
      event_id: @active_project.id,
      event_data: { "target_type" => "Project" },
      created_at: 1.hour.ago
    )

    with_env("RECHECK_PROMPT" => "Review project events") do
      io = StringIO.new
      result = Projects::EventAuditService.call(interval_hours: 24, output: io, dispatch: false)
      assert_equal "Review project events", result[:recheck_prompt]
      assert_equal "Review project events", result[:projects].first[:recheck_prompt]
    end
  end

  test "dispatches separate requests to Hermes workspace profile for each project with events" do
    active_project_2 = Project.create!(
      name: "Second Active Project",
      path: "/tmp/second-active-#{SecureRandom.hex(6)}"
    )
    active_project_2.ensure_project_room!

    # 1 event for @active_project
    event1 = OutputEvent.create!(
      event_type: "message_created",
      event_id: 881,
      event_data: {
        "target_type" => "Message",
        "room_id" => @active_project.project_room.id,
        "content" => "Project 1 status update"
      },
      created_at: 1.hour.ago
    )

    # 1 event for active_project_2
    event2 = OutputEvent.create!(
      event_type: "decision_approved",
      event_id: 882,
      event_data: {
        "target_type" => "ApprovalRequest",
        "room_id" => active_project_2.project_room.id,
        "content" => "Project 2 approved decision"
      },
      created_at: 30.minutes.ago
    )

    # Mock Hermes client
    hermes_client = mock
    dispatched_contents = []

    hermes_client.expects(:chat_completions).twice.with do |payload, options|
      assert_equal "workspace", options[:profile]
      assert_equal Hermes.configuration.dispatch_timeout, options[:timeout]

      content = payload[:messages].first[:content]
      # Verify prompt starts with RECHECK_PROMPT
      assert content.start_with?(Projects::EventAuditService.recheck_prompt)
      # Verify payload has decoded event string
      assert_includes content, "Event ID:"
      assert_includes content, "Payload:"
      dispatched_contents << content
      true
    end.returns({ "choices" => [{ "message" => { "content" => "Noted" } }] })

    io = StringIO.new
    result = Projects::EventAuditService.call(
      interval_hours: 24,
      output: io,
      dispatch: true,
      hermes_client: hermes_client
    )

    assert_equal 2, result[:projects_with_events_count]
    assert_equal 2, dispatched_contents.size

    # Check project 1 request
    p1_content = dispatched_contents.find { |c| c.include?("Active Audit Project") }
    assert p1_content.present?
    assert_includes p1_content, "Project 1 status update"
    assert_includes p1_content, "Event ID: #{event1.id}"

    # Check project 2 request
    p2_content = dispatched_contents.find { |c| c.include?("Second Active Project") }
    assert p2_content.present?
    assert_includes p2_content, "Project 2 approved decision"
    assert_includes p2_content, "Event ID: #{event2.id}"

    # Verify quiet project has no dispatch
    assert_nil dispatched_contents.find { |c| c.include?("Quiet Audit Project") }

    # Verify result records
    assert result[:projects].all? { |p| p[:dispatched] == true }
  end

  test "rescues and logs Hermes dispatch errors without failing the audit" do
    OutputEvent.create!(
      event_type: "project_updated",
      event_id: @active_project.id,
      event_data: { "target_type" => "Project" },
      created_at: 1.hour.ago
    )

    hermes_client = mock
    hermes_client.expects(:chat_completions).raises(StandardError.new("Network timeout to Hermes"))

    io = StringIO.new
    result = Projects::EventAuditService.call(
      interval_hours: 24,
      output: io,
      dispatch: true,
      hermes_client: hermes_client
    )

    assert_equal 1, result[:projects_with_events_count]
    project_result = result[:projects].first
    assert_equal false, project_result[:dispatched]
    assert_equal "Network timeout to Hermes", project_result.dig(:dispatch_result, :error)
    assert_includes io.string, "Failed to dispatch events to Hermes for project"
  end

  private

  def with_env(vars)
    old = {}
    vars.each { |k, v| old[k] = ENV[k]; ENV[k] = v }
    yield
  ensure
    old.each { |k, v| ENV[k] = v }
  end
end
