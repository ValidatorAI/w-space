# frozen_string_literal: true

module Projects
  class EventAuditJob < ApplicationJob
    queue_as :default

    def perform(interval_hours: nil)
      Projects::EventAuditService.call(interval_hours: interval_hours, output: nil)
    end
  end
end
