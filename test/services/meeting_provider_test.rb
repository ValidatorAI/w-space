require "test_helper"

class MeetingProviderTest < ActiveSupport::TestCase
  setup do
    @original_env = ENV.to_h.slice("MEETING_PROVIDER", "BBB_SECRET", "GOOGLE_MEET_ACCESS_TOKEN")
    ENV["MEETING_PROVIDER"] = nil
    ENV["BBB_SECRET"] = nil
    ENV["GOOGLE_MEET_ACCESS_TOKEN"] = nil
  end

  teardown do
    @original_env.each do |key, val|
      ENV[key] = val
    end
  end

  test "active_provider defaults to :none when neither is configured" do
    GoogleMeetingService.stubs(:configured?).returns(false)
    BigBlueButtonService.stubs(:configured?).returns(false)

    assert_equal :none, MeetingProvider.active_provider
    assert_equal false, MeetingProvider.configured?
    assert_equal [], MeetingProvider.available_providers
  end

  test "active_provider prefers Google Meet over BBB when both are configured" do
    GoogleMeetingService.stubs(:configured?).returns(true)
    BigBlueButtonService.stubs(:configured?).returns(true)

    assert_equal :google, MeetingProvider.active_provider
    assert_equal true, MeetingProvider.configured?
    assert_equal true, MeetingProvider.google?
    assert_equal false, MeetingProvider.bbb?
    assert_equal [ :google, :bbb ], MeetingProvider.available_providers
  end

  test "active_provider falls back to BBB when Google Meet is unconfigured" do
    GoogleMeetingService.stubs(:configured?).returns(false)
    BigBlueButtonService.stubs(:configured?).returns(true)

    assert_equal :bbb, MeetingProvider.active_provider
    assert_equal true, MeetingProvider.configured?
    assert_equal false, MeetingProvider.google?
    assert_equal true, MeetingProvider.bbb?
    assert_equal [ :bbb ], MeetingProvider.available_providers
  end

  test "MEETING_PROVIDER env override forces provider choice" do
    GoogleMeetingService.stubs(:configured?).returns(true)
    BigBlueButtonService.stubs(:configured?).returns(true)

    ENV["MEETING_PROVIDER"] = "bbb"
    assert_equal :bbb, MeetingProvider.active_provider
    assert_equal true, MeetingProvider.bbb?

    ENV["MEETING_PROVIDER"] = "google"
    assert_equal :google, MeetingProvider.active_provider
    assert_equal true, MeetingProvider.google?

    ENV["MEETING_PROVIDER"] = "none"
    assert_equal :none, MeetingProvider.active_provider
    assert_equal false, MeetingProvider.configured?
  end

  test "provider_label returns user-friendly display string" do
    assert_equal "Google Meet", MeetingProvider.provider_label(:google)
    assert_equal "BigBlueButton", MeetingProvider.provider_label(:bbb)
    assert_equal "None", MeetingProvider.provider_label(:none)
  end
end
