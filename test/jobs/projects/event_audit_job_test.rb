# frozen_string_literal: true

require "test_helper"

class Projects::EventAuditJobTest < ActiveJob::TestCase
  test "performs event audit using service" do
    Projects::EventAuditService.expects(:call).with(interval_hours: 12, output: nil, force: false, dispatch: true)

    Projects::EventAuditJob.perform_now(interval_hours: 12)
  end
end
