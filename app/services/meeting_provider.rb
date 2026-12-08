class MeetingProvider
  VALID_PROVIDERS = %i[google bbb].freeze

  class << self
    def active_provider
      override = explicit_provider_override
      return override if override.present?

      if GoogleMeetingService.configured?
        :google
      elsif BigBlueButtonService.configured?
        :bbb
      else
        :none
      end
    end

    def explicit_provider_override
      case ENV["MEETING_PROVIDER"].to_s.strip.downcase
      when "google", "meet", "google_meet"
        :google if GoogleMeetingService.configured?
      when "bbb", "bigbluebutton"
        :bbb if BigBlueButtonService.configured?
      when "none", "disabled", "false"
        :none
      else
        nil # auto
      end
    end

    def configured?
      active_provider != :none
    end

    def google?
      active_provider == :google
    end

    def bbb?
      active_provider == :bbb
    end

    def available_providers
      providers = []
      providers << :google if GoogleMeetingService.configured?
      providers << :bbb if BigBlueButtonService.configured?
      providers
    end

    def provider_label(provider = active_provider)
      case provider.to_s.downcase.to_sym
      when :google, :meet, :google_meet
        "Google Meet"
      when :bbb, :bigbluebutton
        "BigBlueButton"
      else
        "None"
      end
    end
  end
end
