# frozen_string_literal: true

require "test_helper"

class ProjectEventCronLoopTest < ActiveSupport::TestCase
  test "resolves interval hours from ENV" do
    with_env("PROJECT_EVENT_CRON_INTERVAL_HOURS" => "8") do
      assert_equal 8.0, ProjectEventCronLoop.resolve_interval_hours
    end
  end

  test "falls back to default interval hours when ENV is blank or invalid" do
    with_env("PROJECT_EVENT_CRON_INTERVAL_HOURS" => "-1") do
      assert_equal 24.0, ProjectEventCronLoop.resolve_interval_hours
    end
  end

  test "enabled? checks ENABLE_PROJECT_EVENT_CRON and legacy ENABLE_PROJECT_EVENT_CRON_LOOP" do
    with_env("ENABLE_PROJECT_EVENT_CRON" => "false") do
      assert_not ProjectEventCronLoop.enabled?
    end

    with_env("ENABLE_PROJECT_EVENT_CRON" => "true") do
      assert ProjectEventCronLoop.enabled?
    end

    with_env("ENABLE_PROJECT_EVENT_CRON" => nil, "ENABLE_PROJECT_EVENT_CRON_LOOP" => "false") do
      assert_not ProjectEventCronLoop.enabled?
    end

    with_env("ENABLE_PROJECT_EVENT_CRON" => nil, "ENABLE_PROJECT_EVENT_CRON_LOOP" => "true") do
      assert ProjectEventCronLoop.enabled?
    end
  end

  test "start! returns nil in test environment" do
    assert_nil ProjectEventCronLoop.start!
    assert_not ProjectEventCronLoop.running?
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
