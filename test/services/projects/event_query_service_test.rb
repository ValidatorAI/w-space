# frozen_string_literal: true

require "test_helper"

class Projects::EventQueryServiceTest < ActiveSupport::TestCase
  setup do
    @project = Project.create!(
      name: "Query Test Project",
      slug: "query-test-project",
      path: "/tmp/query-test-#{SecureRandom.hex(6)}"
    )
    @project_room = @project.ensure_project_room!

    @other_project = Project.create!(
      name: "Other Test Project",
      slug: "other-test-project",
      path: "/tmp/other-test-#{SecureRandom.hex(6)}"
    )
    @other_room = @other_project.ensure_project_room!
  end

  test "returns empty array when project cannot be found" do
    events = Projects::EventQueryService.call(99999999, 1.day.ago, Time.current)
    assert_equal [], events

    events = Projects::EventQueryService.call(project_id: "non-existent-slug", start_date: 1.day.ago)
    assert_equal [], events
  end

  test "returns empty array when start date is after end date" do
    OutputEvent.create!(
      event_type: "project_updated",
      event_id: @project.id,
      event_data: { "target_type" => "Project" },
      created_at: 1.hour.ago
    )

    events = Projects::EventQueryService.call(@project.id, Time.current, 1.day.ago)
    assert_equal [], events
  end

  test "resolves project by integer ID, string ID, slug, and model object" do
    event = OutputEvent.create!(
      event_type: "project_updated",
      event_id: @project.id,
      event_data: { "target_type" => "Project" },
      created_at: 1.hour.ago
    )

    # Integer ID
    events1 = Projects::EventQueryService.call(@project.id, 2.hours.ago, Time.current)
    assert_equal [ event ], events1

    # String ID
    events2 = Projects::EventQueryService.call(@project.id.to_s, 2.hours.ago, Time.current)
    assert_equal [ event ], events2

    # String slug
    events3 = Projects::EventQueryService.call(@project.slug, 2.hours.ago, Time.current)
    assert_equal [ event ], events3

    # Project instance
    events4 = Projects::EventQueryService.call(@project, 2.hours.ago, Time.current)
    assert_equal [ event ], events4
  end

  test "filters events strictly within the specified start and end date range" do
    past_event = OutputEvent.create!(
      event_type: "project_updated",
      event_id: @project.id,
      event_data: { "target_type" => "Project" },
      created_at: 5.days.ago
    )
    matching_event = OutputEvent.create!(
      event_type: "project_updated",
      event_id: @project.id,
      event_data: { "target_type" => "Project" },
      created_at: 2.days.ago
    )
    future_event = OutputEvent.create!(
      event_type: "project_updated",
      event_id: @project.id,
      event_data: { "target_type" => "Project" },
      created_at: 1.hour.from_now
    )

    events = Projects::EventQueryService.call(@project.id, 3.days.ago, 1.day.ago)

    assert_includes events, matching_event
    assert_not_includes events, past_event
    assert_not_includes events, future_event
  end

  test "parses string dates and defaults end_date to Time.current" do
    event = OutputEvent.create!(
      event_type: "project_updated",
      event_id: @project.id,
      event_data: { "target_type" => "Project" },
      created_at: 2.hours.ago
    )

    start_str = 1.day.ago.iso8601
    events = Projects::EventQueryService.call(
      project_id: @project.id,
      start_date: start_str
    )

    assert_equal [ event ], events
  end

  test "parses Date objects correctly with beginning and end of day" do
    event = OutputEvent.create!(
      event_type: "project_updated",
      event_id: @project.id,
      event_data: { "target_type" => "Project" },
      created_at: Time.current
    )

    events = Projects::EventQueryService.call(@project.id, Date.today, Date.today)
    assert_includes events, event
  end

  test "returns room messages and approvals for the project room, excluding other projects" do
    user = users(:david)

    # Message in project's room
    msg_event = OutputEvent.create!(
      event_type: "message_created",
      event_id: 301,
      event_data: {
        "target_type" => "Message",
        "room_id" => @project_room.id,
        "content" => "Discussing project architecture",
        "actor" => { "username" => user.name }
      },
      created_at: 30.minutes.ago
    )

    # Approval decision in project's room
    approval_event = OutputEvent.create!(
      event_type: "decision_approved",
      event_id: 302,
      event_data: {
        "target_type" => "ApprovalRequest",
        "room_id" => @project_room.id,
        "approval_request_action" => "approve",
        "status" => "approved",
        "content" => "Deploy migration"
      },
      created_at: 20.minutes.ago
    )

    # Event in another project's room
    other_event = OutputEvent.create!(
      event_type: "message_created",
      event_id: 303,
      event_data: {
        "target_type" => "Message",
        "room_id" => @other_room.id,
        "content" => "Unrelated project message"
      },
      created_at: 10.minutes.ago
    )

    # Attention item / blocker linked to project
    blocker_event = OutputEvent.create!(
      event_type: "blocker_created",
      event_id: 304,
      event_data: {
        "target_type" => "AttentionItem",
        "project_id" => @project.id,
        "content" => "API dependency down"
      },
      created_at: 5.minutes.ago
    )

    events = Projects::EventQueryService.call(@project.id, 1.hour.ago, Time.current)

    assert_includes events, msg_event
    assert_includes events, approval_event
    assert_includes events, blocker_event
    assert_not_includes events, other_event
  end

  test "event_audit_service convenience method delegates to event_query_service" do
    event = OutputEvent.create!(
      event_type: "project_updated",
      event_id: @project.id,
      event_data: { "target_type" => "Project" },
      created_at: 10.minutes.ago
    )

    events = Projects::EventAuditService.events_for_project(@project.id, 1.hour.ago, Time.current)
    assert_equal [ event ], events
  end
end
