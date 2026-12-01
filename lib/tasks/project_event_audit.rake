# frozen_string_literal: true

namespace :projects do
  desc "Audit and log events fired for active projects within the configured cron interval (hours)"
  task :audit_events, [ :interval_hours, :force, :dispatch ] => :environment do |_t, args|
    interval_hours = args[:interval_hours]
    force = ActiveModel::Type::Boolean.new.cast(args[:force]) || false
    dispatch = args[:dispatch].nil? ? true : ActiveModel::Type::Boolean.new.cast(args[:dispatch])
    Projects::EventAuditService.call(interval_hours: interval_hours, force: force, dispatch: dispatch)
  end
end

namespace :cron do
  desc "Daily project event audit cron (interval configurable via PROJECT_EVENT_CRON_INTERVAL_HOURS)"
  task daily_project_events: "projects:audit_events"
end
