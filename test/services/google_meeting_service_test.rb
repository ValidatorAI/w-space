require "test_helper"

class GoogleMeetingServiceTest < ActiveSupport::TestCase
  setup do
    GoogleMeetingService.reset_cached_token!
    @original_env = ENV.to_h.slice(
      "GOOGLE_MEET_ACCESS_TOKEN",
      "GOOGLE_CLIENT_ID",
      "GOOGLE_CLIENT_SECRET",
      "GOOGLE_REFRESH_TOKEN",
      "GOOGLE_CALENDAR_ID",
      "GOOGLE_SERVICE_ACCOUNT_KEY",
      "GOOGLE_SERVICE_ACCOUNT_FILE"
    )
    ENV["GOOGLE_MEET_ACCESS_TOKEN"] = nil
    ENV["GOOGLE_CLIENT_ID"] = nil
    ENV["GOOGLE_CLIENT_SECRET"] = nil
    ENV["GOOGLE_REFRESH_TOKEN"] = nil
    ENV["GOOGLE_SERVICE_ACCOUNT_KEY"] = nil
    ENV["GOOGLE_SERVICE_ACCOUNT_FILE"] = nil
  end

  teardown do
    GoogleMeetingService.reset_cached_token!
    @original_env.each do |key, val|
      ENV[key] = val
    end
  end

  test "configured? is false when no Google credentials are set" do
    assert_equal false, GoogleMeetingService.configured?
  end

  test "configured? is true with direct access token" do
    ENV["GOOGLE_MEET_ACCESS_TOKEN"] = "test-token"
    assert_equal true, GoogleMeetingService.configured?
  end

  test "configured? is true with OAuth2 client credentials and refresh token" do
    ENV["GOOGLE_CLIENT_ID"] = "test-client-id"
    ENV["GOOGLE_CLIENT_SECRET"] = "test-client-secret"
    ENV["GOOGLE_REFRESH_TOKEN"] = "test-refresh-token"
    assert_equal true, GoogleMeetingService.configured?
  end

  test "configured? is true with service account key" do
    ENV["GOOGLE_SERVICE_ACCOUNT_KEY"] = '{"type":"service_account"}'
    assert_equal true, GoogleMeetingService.configured?
  end

  test "create_meeting calls Google Calendar API and returns hangout_link" do
    ENV["GOOGLE_MEET_ACCESS_TOKEN"] = "valid-token"

    stub_request(:post, "https://www.googleapis.com/calendar/v3/calendars/primary/events?conferenceDataVersion=1")
      .with(
        headers: {
          "Authorization" => "Bearer valid-token",
          "Content-Type" => "application/json"
        }
      )
      .to_return(
        status: 200,
        headers: { "Content-Type" => "application/json" },
        body: {
          id: "google-event-123",
          summary: "Project X - Standup",
          hangoutLink: "https://meet.google.com/abc-defg-hij",
          status: "confirmed"
        }.to_json
      )

    result = GoogleMeetingService.create_meeting(
      name: "Project X - Standup",
      meeting_id: "meeting-req-1"
    )

    assert_equal "google-event-123", result[:id]
    assert_equal "https://meet.google.com/abc-defg-hij", result[:hangout_link]
    assert_equal "https://meet.google.com/abc-defg-hij", result[:url]
    assert_equal "https://meet.google.com/abc-defg-hij", result[:join_url]
  end

  test "get_meetings queries Google Calendar API and returns active events" do
    ENV["GOOGLE_MEET_ACCESS_TOKEN"] = "valid-token"

    stub_request(:get, %r{https://www.googleapis.com/calendar/v3/calendars/primary/events})
      .with(headers: { "Authorization" => "Bearer valid-token" })
      .to_return(
        status: 200,
        headers: { "Content-Type" => "application/json" },
        body: {
          items: [
            {
              id: "google-event-123",
              summary: "Project X - Standup",
              hangoutLink: "https://meet.google.com/abc-defg-hij",
              status: "confirmed"
            }
          ]
        }.to_json
      )

    results = GoogleMeetingService.get_meetings

    assert_equal 1, results.size
    assert_equal "google-event-123", results.first[:id]
    assert_equal "https://meet.google.com/abc-defg-hij", results.first[:hangout_link]
  end

  test "refresh_access_token fetches and caches access token" do
    ENV["GOOGLE_CLIENT_ID"] = "client-id"
    ENV["GOOGLE_CLIENT_SECRET"] = "client-secret"
    ENV["GOOGLE_REFRESH_TOKEN"] = "refresh-token"

    stub_request(:post, "https://oauth2.googleapis.com/token")
      .with(
        body: {
          client_id: "client-id",
          client_secret: "client-secret",
          refresh_token: "refresh-token",
          grant_type: "refresh_token"
        }
      )
      .to_return(
        status: 200,
        headers: { "Content-Type" => "application/json" },
        body: {
          access_token: "refreshed-token",
          expires_in: 3600
        }.to_json
      )

    token = GoogleMeetingService.send(:fetch_access_token)
    assert_equal "refreshed-token", token

    # Second call should use cache without HTTP request
    assert_equal "refreshed-token", GoogleMeetingService.send(:fetch_access_token)
  end
end
