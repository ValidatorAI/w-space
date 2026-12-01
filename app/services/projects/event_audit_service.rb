# frozen_string_literal: true

module Projects
  class EventAuditService
    DEFAULT_INTERVAL_HOURS = 24.0

    class << self
      def enabled?
        raw = ENV["ENABLE_PROJECT_EVENT_CRON"]
        raw = ENV["ENABLE_PROJECT_EVENT_CRON_LOOP"] if raw.nil?
        raw = ENV["PROJECT_EVENT_CRON_ENABLED"] if raw.nil?
        return true if raw.nil?

        ActiveModel::Type::Boolean.new.cast(raw)
      end

      def recheck_prompt
        ENV["RECHECK_PROMPT"].presence || ENV["recheck_prompt"].presence
      end

      def call(interval_hours: nil, output: $stdout, force: false, recheck_prompt: nil)
        unless force || enabled?
          message = "[ProjectEventAudit] Skipped: project event cron is disabled (ENABLE_PROJECT_EVENT_CRON=false)."
          if output.respond_to?(:puts)
            output.puts(message)
          else
            Rails.logger.info(message)
          end
          return {
            enabled: false,
            message: message,
            projects_with_events_count: 0,
            projects: []
          }
        end

        new(interval_hours: interval_hours, output: output, recheck_prompt: recheck_prompt).call
      end

      def events_for_project(project_id, start_date, end_date = Time.current)
        Projects::EventQueryService.call(project_id, start_date, end_date)
      end
    end

    attr_reader :interval_hours, :output, :recheck_prompt

    def initialize(interval_hours: nil, output: $stdout, recheck_prompt: nil)
      @interval_hours = resolve_interval_hours(interval_hours)
      @output = output
      @recheck_prompt = recheck_prompt.presence || self.class.recheck_prompt
    end

    def call
      window_end = Time.current
      window_start = interval_hours.hours.ago

      active_projects = load_active_projects
      recent_events = OutputEvent.where(created_at: window_start..window_end).order(created_at: :asc).to_a

      # Group events by resolved project_id
      events_by_project = Hash.new { |h, k| h[k] = [] }
      recent_events.each do |event|
        pid = resolve_event_project_id(event)
        events_by_project[pid] << event if pid.present?
      end

      audit_results = []

      active_projects.each do |project|
        events = events_by_project[project.id]
        next if events.empty?

        log_project_events(project: project, events: events, window_start: window_start, window_end: window_end)

        audit_results << {
          project_id: project.id,
          project_name: project.display_name,
          project_slug: project.slug,
          events_count: events.size,
          events: events,
          recheck_prompt: recheck_prompt
        }
      end

      {
        interval_hours: interval_hours,
        window_start: window_start,
        window_end: window_end,
        total_active_projects: active_projects.size,
        projects_with_events_count: audit_results.size,
        recheck_prompt: recheck_prompt,
        projects: audit_results
      }
    end

    private

    def resolve_interval_hours(custom_interval)
      raw = custom_interval.presence || ENV["PROJECT_EVENT_CRON_INTERVAL_HOURS"]
      hours = raw.to_f
      hours.positive? ? hours : DEFAULT_INTERVAL_HOURS
    end

    def load_active_projects
      Project.includes(:rooms).to_a.reject(&:archived?)
    end

    def resolve_event_project_id(event)
      payload = event.event_data.is_a?(Hash) ? event.event_data : {}

      raw_id = payload["project_id"].presence
      raw_id ||= payload.dig("content_payload", "project", "id").presence
      raw_id ||= payload.dig("content_payload", "project_id").presence

      if raw_id.blank? && payload["target_type"] == "Project"
        raw_id = event.event_id
      end

      if raw_id.blank? && (kp = payload["knowledge_path"]).present?
        if (match = kp.match(%r{/projects/(\d+)}))
          raw_id = match[1]
        end
      end

      if raw_id.blank?
        room_id = payload["room_id"].presence || payload.dig("content_payload", "room_id").presence
        raw_id = Room.find_by(id: room_id)&.project_id if room_id.present?
      end

      if raw_id.blank? && payload["target_type"].present? && event.event_id.present?
        klass = payload["target_type"].to_s.safe_constantize
        if klass && klass < ApplicationRecord && (record = klass.find_by(id: event.event_id))
          raw_id = record.project_id if record.respond_to?(:project_id)
          raw_id ||= record.room&.project_id if record.respond_to?(:room) && record.room
        end
      end

      raw_id.present? ? raw_id.to_i : nil
    end

    def log_project_events(project:, events:, window_start:, window_end:)
      header = "[ProjectEventAudit] Active Project '#{project.display_name}' (ID: #{project.id}, Slug: #{project.slug}) had #{events.size} event(s) in the past #{interval_hours} hour(s) [#{window_start.utc.strftime('%Y-%m-%d %H:%M:%S UTC')} - #{window_end.utc.strftime('%Y-%m-%d %H:%M:%S UTC')}]:"

      lines = [
        "=" * 80,
        header,
        "-" * 80
      ]

      events.each_with_index do |event, index|
        lines << format_event_line(event, index + 1)
      end

      lines << ("=" * 80)
      log_message = lines.join("\n")

      if output.respond_to?(:puts)
        output.puts(log_message)
      else
        Rails.logger.info(log_message)
      end
    end

    def format_event_line(event, index)
      occurred_at = event.created_at&.utc&.strftime("%Y-%m-%d %H:%M:%S UTC") || "Unknown time"
      event_type = event.event_type
      event_id = event.event_id || event.id
      target_type = event.event_data["target_type"].presence || "N/A"

      actor_name = event.event_data.dig("actor", "username").presence ||
                   event.event_data.dig("actor", "full_name").presence ||
                   event.event_data.dig("actor", "type").presence ||
                   "System"

      summary = event_summary(event)

      line = "  #{index}. [#{occurred_at}] Event: #{event_type} | ID: #{event_id} | Target: #{target_type} | Actor: #{actor_name}"
      line += " | Summary: #{summary}" if summary.present?
      line
    end

    def event_summary(event)
      content = event.event_data["content"].presence ||
                event.event_data.dig("content_payload", "text").presence

      return %("#{content.truncate(80)}") if content.present?

      changed_fields = event.event_data["changed_fields"]
      return "Changed fields: #{changed_fields.join(', ')}" if changed_fields.is_a?(Array) && changed_fields.any?

      nil
    end
  end
end
