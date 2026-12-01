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

      def call(interval_hours: nil, output: $stdout, force: false, recheck_prompt: nil, dispatch: true, hermes_client: nil)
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

        new(
          interval_hours: interval_hours,
          output: output,
          recheck_prompt: recheck_prompt,
          dispatch: dispatch,
          hermes_client: hermes_client
        ).call
      end

      def events_for_project(project_id, start_date, end_date = Time.current)
        Projects::EventQueryService.call(project_id, start_date, end_date)
      end
    end

    attr_reader :interval_hours, :output, :recheck_prompt, :dispatch, :hermes_client

    def initialize(interval_hours: nil, output: $stdout, recheck_prompt: nil, dispatch: true, hermes_client: nil)
      @interval_hours = resolve_interval_hours(interval_hours)
      @output = output
      @recheck_prompt = recheck_prompt.presence || self.class.recheck_prompt
      @dispatch = dispatch
      @hermes_client = hermes_client
    end

    def call
      window_end = Time.current
      window_start = interval_hours.hours.ago

      active_projects = load_active_projects

      log_active_projects_summary(active_projects)

      audit_results = []

      active_projects.each do |project|
        events = self.class.events_for_project(project.id, window_start, window_end)
        next if events.empty?

        log_project_events(project: project, events: events, window_start: window_start, window_end: window_end)

        dispatch_result = nil
        if dispatch
          dispatch_result = dispatch_project_events_to_hermes(project: project, events: events)
        end

        audit_results << {
          project_id: project.id,
          project_name: project.display_name,
          project_slug: project.slug,
          events_count: events.size,
          events: events,
          recheck_prompt: recheck_prompt,
          dispatched: dispatch_result&.dig(:success) || false,
          dispatch_result: dispatch_result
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

    def workspace_profile
      ENV["OUTPUT_WORKSPACE_PROFILE"].presence || "workspace"
    end

    def dispatch_project_events_to_hermes(project:, events:)
      client = hermes_client || Hermes::Client.new
      profile = workspace_profile
      message_content = build_recheck_message(project: project, events: events)

      payload = {
        messages: [
          {
            role: "user",
            content: message_content
          }
        ]
      }

      timeout = Hermes.configuration.dispatch_timeout

      response = client.chat_completions(payload, profile: profile, timeout: timeout)

      log_dispatch_success(project: project, profile: profile, events_count: events.size)

      {
        success: true,
        profile: profile,
        response: response
      }
    rescue StandardError => e
      log_dispatch_error(project: project, error: e)
      {
        success: false,
        profile: profile,
        error: e.message,
        error_class: e.class.name
      }
    end

    def build_recheck_message(project:, events:)
      prefix = recheck_prompt.presence || "Review recent project events and summarize status or blockers."

      lines = [
        prefix,
        "",
        "Project: #{project.display_name} (ID: #{project.id}, Slug: #{project.slug})",
        "Recent Events Count: #{events.size} in past #{interval_hours} hour(s)",
        "",
        "Events:"
      ]

      events.each_with_index do |event, index|
        lines << decode_event_to_string(event, index + 1)
      end

      lines.join("\n")
    end

    def decode_event_to_string(event, index)
      occurred_at = event.created_at&.utc&.iso8601 || "unknown"
      payload_str = event.event_data.is_a?(Hash) ? event.event_data.to_json : event.event_data.to_s
      target_type = event.event_data.is_a?(Hash) ? (event.event_data["target_type"] || "N/A") : "N/A"

      "#{index}. [#{occurred_at}] Event ID: #{event.id} | Type: #{event.event_type} | Target: #{target_type}\n   Payload: #{payload_str}"
    end

    def log_active_projects_summary(active_projects)
      summary = if active_projects.any?
        projects_list = active_projects.map { |p| "#{p.display_name} (ID: #{p.id}, Slug: #{p.slug})" }.join(", ")
        "[ProjectEventAudit] Active project(s) to inspect (#{active_projects.size}): #{projects_list}"
      else
        "[ProjectEventAudit] No active projects found."
      end

      if output.respond_to?(:puts)
        output.puts(summary)
      else
        Rails.logger.info(summary)
      end
    end

    def log_dispatch_success(project:, profile:, events_count:)
      msg = "[ProjectEventAudit] Dispatched #{events_count} event(s) for project '#{project.display_name}' (ID: #{project.id}) to Hermes workspace profile '#{profile}'."
      if output.respond_to?(:puts)
        output.puts(msg)
      else
        Rails.logger.info(msg)
      end
    end

    def log_dispatch_error(project:, error:)
      msg = "[ProjectEventAudit] Failed to dispatch events to Hermes for project '#{project.display_name}' (ID: #{project.id}): #{error.class}: #{error.message}"
      if output.respond_to?(:puts)
        output.puts(msg)
      else
        Rails.logger.error(msg)
      end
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
