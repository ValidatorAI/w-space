# frozen_string_literal: true

module Projects
  class EventQueryService
    class << self
      def call(*args, **kwargs)
        new(*args, **kwargs).call
      end
    end

    attr_reader :project, :start_time, :end_time

    def initialize(*args, **kwargs)
      raw_project = kwargs[:project_id] || kwargs[:project] || args[0]
      raw_start = kwargs[:start_date] || kwargs[:start_time] || args[1]
      raw_end = kwargs[:end_date] || kwargs[:end_time] || args[2]

      @project = resolve_project(raw_project)
      @start_time = parse_start_time(raw_start)
      @end_time = parse_end_time(raw_end)
    end

    def call
      return [] if project.nil? || start_time.nil? || end_time.nil?
      return [] if start_time > end_time

      project_room_ids = Room.where(project_id: project.id).pluck(:id).to_set

      events = OutputEvent.where(created_at: start_time..end_time).order(created_at: :asc).to_a

      events.select do |event|
        event_related_to_project?(event, project_room_ids)
      end
    end

    private

    def resolve_project(raw_project)
      return nil if raw_project.blank?
      return raw_project if raw_project.is_a?(Project)

      Project.find_by(id: raw_project) ||
        Project.find_by(slug: raw_project.to_s)
    end

    def parse_start_time(value)
      return nil if value.blank?

      case value
      when Time, DateTime
        value.in_time_zone
      when Date
        value.in_time_zone.beginning_of_day
      when String
        parsed = Time.zone.parse(value) rescue nil
        parsed ||= Time.parse(value).in_time_zone rescue nil
        parsed
      when Numeric
        Time.zone.at(value)
      else
        nil
      end
    end

    def parse_end_time(value)
      return Time.current if value.nil?

      case value
      when Time, DateTime
        value.in_time_zone
      when Date
        value.in_time_zone.end_of_day
      when String
        parsed = Time.zone.parse(value) rescue nil
        parsed ||= Time.parse(value).in_time_zone rescue nil
        parsed
      when Numeric
        Time.zone.at(value)
      else
        Time.current
      end
    end

    def event_related_to_project?(event, project_room_ids)
      payload = event.event_data.is_a?(Hash) ? event.event_data : {}

      # 1. Direct project_id in event_data
      if payload["project_id"].present? && payload["project_id"].to_s == project.id.to_s
        return true
      end

      # 2. Project ID in content_payload
      content_project_id = payload.dig("content_payload", "project", "id") ||
                           payload.dig("content_payload", "project_id")
      if content_project_id.present? && content_project_id.to_s == project.id.to_s
        return true
      end

      # 3. Target is Project with event_id matching project.id
      if payload["target_type"] == "Project" && event.event_id.to_s == project.id.to_s
        return true
      end

      # 4. Room association (messages, approval requests, and room events in project's rooms)
      room_id = payload["room_id"].presence || payload.dig("content_payload", "room_id").presence
      if room_id.present? && project_room_ids.include?(room_id.to_i)
        return true
      end

      # 5. Knowledge path containing the project id
      knowledge_path = payload["knowledge_path"]
      if knowledge_path.present? && knowledge_path.include?("/projects/#{project.id}")
        return true
      end

      # 6. Fallback entity resolution (e.g., target records linked to project or room)
      if payload["target_type"].present? && event.event_id.present?
        klass = payload["target_type"].to_s.safe_constantize
        if klass && klass < ApplicationRecord && (record = klass.find_by(id: event.event_id))
          return true if record.respond_to?(:project_id) && record.project_id.to_s == project.id.to_s
          return true if record.respond_to?(:room_id) && project_room_ids.include?(record.room_id.to_i)
          return true if record.respond_to?(:room) && record.room && record.room.project_id.to_s == project.id.to_s
        end
      end

      false
    end
  end
end
