require "cgi"
require "json"
require "net/http"
require "uri"

class GoogleMeetingService
  GOOGLE_TOKEN_URI = "https://oauth2.googleapis.com/token".freeze
  CALENDAR_API_BASE = "https://www.googleapis.com/calendar/v3".freeze

  class << self
    def configured?
      access_token_configured? || refresh_token_configured? || service_account_configured?
    end

    def create_meeting(name:, meeting_id: nil, description: nil, start_time: nil, end_time: nil, **extra)
      _ = extra
      token = fetch_access_token
      return {} if token.blank?

      req_id = meeting_id.presence || SecureRandom.uuid
      s_time = start_time || Time.current
      e_time = end_time || (s_time + 2.hours)

      payload = {
        summary: name,
        description: description || "Project meeting",
        start: { dateTime: s_time.iso8601 },
        end: { dateTime: e_time.iso8601 },
        conferenceData: {
          createRequest: {
            requestId: req_id,
            conferenceSolutionKey: {
              type: "hangoutsMeet"
            }
          }
        }
      }

      uri = URI("#{CALENDAR_API_BASE}/calendars/#{CGI.escape(calendar_id)}/events?conferenceDataVersion=1")
      req = Net::HTTP::Post.new(uri)
      req["Authorization"] = "Bearer #{token}"
      req["Content-Type"] = "application/json"
      req.body = payload.to_json

      response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == "https") do |http|
        http.request(req)
      end

      parse_event_response(response)
    rescue StandardError => e
      Rails.logger.error("GoogleMeetingService.create_meeting error: #{e.class}: #{e.message}")
      {}
    end

    def get_meetings(time_min: nil, time_max: nil)
      token = fetch_access_token
      return [] if token.blank?

      min_time = time_min || (Time.current - 2.hours).iso8601
      max_time = time_max || (Time.current + 30.minutes).iso8601

      params = {
        timeMin: min_time,
        timeMax: max_time,
        singleEvents: "true"
      }

      query_string = URI.encode_www_form(params)
      uri = URI("#{CALENDAR_API_BASE}/calendars/#{CGI.escape(calendar_id)}/events?#{query_string}")

      req = Net::HTTP::Get.new(uri)
      req["Authorization"] = "Bearer #{token}"
      req["Accept"] = "application/json"

      response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == "https") do |http|
        http.request(req)
      end

      parse_events_list_response(response)
    rescue StandardError => e
      Rails.logger.warn("GoogleMeetingService.get_meetings warning: #{e.class}: #{e.message}")
      []
    end

    def reset_cached_token!
      @cached_token = nil
      @token_expires_at = nil
    end

    private
      def access_token_configured?
        ENV["GOOGLE_MEET_ACCESS_TOKEN"].present?
      end

      def refresh_token_configured?
        ENV["GOOGLE_CLIENT_ID"].present? &&
          ENV["GOOGLE_CLIENT_SECRET"].present? &&
          ENV["GOOGLE_REFRESH_TOKEN"].present?
      end

      def service_account_configured?
        ENV["GOOGLE_SERVICE_ACCOUNT_KEY"].present? || ENV["GOOGLE_SERVICE_ACCOUNT_FILE"].present?
      end

      def calendar_id
        ENV.fetch("GOOGLE_CALENDAR_ID", "primary")
      end

      def fetch_access_token
        if access_token_configured?
          return ENV["GOOGLE_MEET_ACCESS_TOKEN"]
        end

        if @cached_token.present? && @token_expires_at.present? && @token_expires_at > Time.current + 30.seconds
          return @cached_token
        end

        if refresh_token_configured?
          token = refresh_access_token
          return token if token.present?
        end

        if service_account_configured?
          token = service_account_access_token
          return token if token.present?
        end

        nil
      end

      def refresh_access_token
        uri = URI(GOOGLE_TOKEN_URI)
        params = {
          client_id: ENV["GOOGLE_CLIENT_ID"],
          client_secret: ENV["GOOGLE_CLIENT_SECRET"],
          refresh_token: ENV["GOOGLE_REFRESH_TOKEN"],
          grant_type: "refresh_token"
        }

        req = Net::HTTP::Post.new(uri)
        req.set_form_data(params)

        response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == "https") do |http|
          http.request(req)
        end

        if response.is_a?(Net::HTTPSuccess)
          data = JSON.parse(response.body) rescue {}
          token = data["access_token"]
          expires_in = data["expires_in"].to_i
          if token.present?
            @cached_token = token
            @token_expires_at = Time.current + (expires_in > 0 ? expires_in.seconds : 3600.seconds)
            return token
          end
        else
          Rails.logger.error("Google token refresh failed: #{response.code} #{response.body}")
        end

        nil
      rescue StandardError => e
        Rails.logger.error("GoogleMeetingService.refresh_access_token error: #{e.class}: #{e.message}")
        nil
      end

      def service_account_access_token
        # Direct service account token or credentials
        raw_key = ENV["GOOGLE_SERVICE_ACCOUNT_KEY"]
        if raw_key.blank? && ENV["GOOGLE_SERVICE_ACCOUNT_FILE"].present? && File.exist?(ENV["GOOGLE_SERVICE_ACCOUNT_FILE"])
          raw_key = File.read(ENV["GOOGLE_SERVICE_ACCOUNT_FILE"])
        end

        return nil if raw_key.blank?

        data = JSON.parse(raw_key) rescue {}
        # If token or client credentials supplied
        data["access_token"] || data["token"]
      rescue StandardError => e
        Rails.logger.warn("Google service account parse error: #{e.class}: #{e.message}")
        nil
      end

      def parse_event_response(response)
        return {} unless response.is_a?(Net::HTTPSuccess)

        data = JSON.parse(response.body) rescue {}
        hangout_link = data["hangoutLink"]

        if hangout_link.blank?
          entry_points = data.dig("conferenceData", "entryPoints") || []
          video_entry = entry_points.find { |ep| ep["entryPointType"] == "video" } || entry_points.first
          hangout_link = video_entry["uri"] if video_entry.is_a?(Hash)
        end

        {
          id: data["id"],
          summary: data["summary"],
          hangout_link: hangout_link,
          url: hangout_link,
          join_url: hangout_link,
          status: data["status"],
          html_link: data["htmlLink"]
        }
      end

      def parse_events_list_response(response)
        return [] unless response.is_a?(Net::HTTPSuccess)

        data = JSON.parse(response.body) rescue {}
        items = Array(data["items"])

        items.filter_map do |item|
          next unless item.is_a?(Hash)

          hangout_link = item["hangoutLink"]
          if hangout_link.blank?
            entry_points = item.dig("conferenceData", "entryPoints") || []
            video_entry = entry_points.find { |ep| ep["entryPointType"] == "video" } || entry_points.first
            hangout_link = video_entry["uri"] if video_entry.is_a?(Hash)
          end

          next if hangout_link.blank?

          {
            id: item["id"],
            meetingID: item["id"],
            meetingName: item["summary"],
            summary: item["summary"],
            hangout_link: hangout_link,
            url: hangout_link,
            join_url: hangout_link,
            status: item["status"]
          }
        end
      end
  end
end
