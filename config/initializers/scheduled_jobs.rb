# Scheduled jobs for MCP Agent Chat
#
# These jobs should be run on a schedule using your preferred job scheduler.
# Examples for different schedulers:
#
# == Cron (using whenever gem or system cron) ==
#
#   # Every minute - check agent presence
#   * * * * * cd /path/to/app && bin/rails runner "AgentPresenceCheckJob.perform_later"
#
#   # Every 5 minutes - cleanup expired reservations
#   */5 * * * * cd /path/to/app && bin/rails runner "FileReservationCleanupJob.perform_later"
#
#   # Every minute - reconcile stale event dispatches & query Hermes health
#   * * * * * cd /path/to/app && bin/rails runner "OutputEvents::ReconcileDispatchesJob.perform_later"
#
#   # Every 1 second - dispatch the next undispatched AI task to Hermes via the configured profile
#   * * * * * cd /path/to/app && AI_TASK_DISPATCH_INTERVAL_SECONDS=1 bin/rails runner "AiTaskDispatchPollJob.perform_later"
#
#   # Daily (or every N hours) - audit active projects for fired events within the interval
#   0 * * * * cd /path/to/app && bin/rake projects:audit_events
#   # or with custom interval override:
#   # 0 0 * * * cd /path/to/app && PROJECT_EVENT_CRON_INTERVAL_HOURS=24 bin/rails runner "Projects::EventAuditJob.perform_later"
#
# == Resque Scheduler ==
#
#   # config/resque_schedule.yml
#   agent_presence_check:
#     cron: "* * * * *"
#     class: AgentPresenceCheckJob
#     queue: default
#     description: "Check and update agent presence status"
#
#   file_reservation_cleanup:
#     cron: "*/5 * * * *"
#     class: FileReservationCleanupJob
#     queue: default
#     description: "Cleanup expired file reservations"
#
#   output_events_reconcile_dispatches:
#     cron: "* * * * *"
#     class: OutputEvents::ReconcileDispatchesJob
#     queue: default
#     description: "Reconcile stale output event dispatch groups and query Hermes status"
#
#   project_event_audit:
#     cron: "0 0 * * *"
#     class: Projects::EventAuditJob
#     queue: default
#     description: "Audit active projects and log events fired during the interval"
#
# == Solid Queue (Rails 8+) ==
#
#   # config/recurring.yml
#   agent_presence_check:
#     schedule: every minute
#     class: AgentPresenceCheckJob
#
#   file_reservation_cleanup:
#     schedule: every minute
#     class: FileReservationCleanupJob
#
#   output_events_reconcile_dispatches:
#     schedule: every minute
#     class: OutputEvents::ReconcileDispatchesJob
#
#   project_event_audit:
#     schedule: every day
#     class: Projects::EventAuditJob

Rails.application.config.to_prepare do
  if defined?(SolidQueue) && Rails.application.config.active_job.queue_adapter == :solid_queue
    # Keep the reservation cleanup periodic while the app's recurring scheduler is enabled.
    # The actual schedule is configured in config/recurring.yml.
  end
end
