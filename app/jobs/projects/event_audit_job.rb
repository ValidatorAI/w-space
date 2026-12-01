# frozen_string_literal: true

module Projects
  class EventAuditJob < ApplicationJob
    queue_as :default

    def perform(interval_hours: nil, force: false, dispatch: true)
      Projects::EventAuditService.call(interval_hours: interval_hours, output: nil, force: force, dispatch: dispatch)
    end
  end
end
