# frozen_string_literal: true

class ProjectEventCronLoop
  DEFAULT_INTERVAL_HOURS = 24.0

  class << self
    def start!
      return if Rails.env.test?
      return if running?
      return unless enabled?

      interval_hours = resolve_interval_hours
      interval_seconds = interval_hours * 3600.0

      @thread = Thread.new do
        loop do
          begin
            Projects::EventAuditJob.perform_now(interval_hours: interval_hours)
          rescue StandardError => e
            Rails.logger.warn("[ProjectEventCronLoop] cycle failed: #{e.class}: #{e.message}")
          end

          sleep interval_seconds
        end
      end

      @thread.report_on_exception = false
      @thread
    end

    def stop!
      return unless running?

      @thread.kill
      @thread = nil
    end

    def running?
      @thread.present? && @thread.alive?
    end

    def enabled?
      ActiveModel::Type::Boolean.new.cast(ENV.fetch("ENABLE_PROJECT_EVENT_CRON_LOOP", "true"))
    end

    def resolve_interval_hours
      hours = ENV.fetch("PROJECT_EVENT_CRON_INTERVAL_HOURS", DEFAULT_INTERVAL_HOURS.to_s).to_f
      hours.positive? ? hours : DEFAULT_INTERVAL_HOURS
    end
  end
end
