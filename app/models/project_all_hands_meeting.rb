class ProjectAllHandsMeeting < ApplicationRecord
  belongs_to :project

  has_many :takeaways, class_name: "ProjectAllHandsTakeaway", dependent: :destroy
  has_many :action_items, class_name: "ProjectAllHandsActionItem", dependent: :destroy
  has_many :decisions, class_name: "ProjectAllHandsDecision", dependent: :destroy

  validates :title, presence: true
  validates :provider, presence: true, inclusion: { in: %w[bbb google] }
  validates :bbb_meeting_id, presence: true, uniqueness: true
  validates :moderator_pw, presence: true
  validates :attendee_pw, presence: true

  before_validation :set_defaults, on: :create

  scope :ordered, -> { order(position: :asc, created_at: :desc) }

  def pending_action_items_count
    action_items.pending.count
  end

  def google?
    provider.to_s == "google"
  end

  def bbb?
    provider.to_s == "bbb"
  end

  def provider_label
    MeetingProvider.provider_label(provider)
  end

  def create_meeting!
    if google?
      create_in_google_meet!
    else
      create_in_big_blue_button!
    end
  end

  def create_in_google_meet!
    self.bbb_meeting_id ||= "google-meeting-#{project_id}-#{SecureRandom.uuid}"
    self.moderator_pw ||= SecureRandom.alphanumeric(16)
    self.attendee_pw ||= SecureRandom.alphanumeric(16)

    response = GoogleMeetingService.create_meeting(
      name: project_meeting_name,
      meeting_id: bbb_meeting_id,
      description: "Project All-Hands Meeting for #{project&.display_name}"
    )

    link = response[:hangout_link] || response[:url] || response[:join_url]
    self.join_url = link.presence || "https://meet.google.com/new"
    self.running = true
    self.started_at ||= Time.current
    self.last_seen_at = Time.current
    save!
    self
  end

  def create_in_big_blue_button!
    self.bbb_meeting_id ||= "project-all-hands-#{project_id}-#{SecureRandom.uuid}"
    self.moderator_pw ||= SecureRandom.alphanumeric(16)
    self.attendee_pw ||= SecureRandom.alphanumeric(16)

    response = BigBlueButtonService.create_meeting(
      name: project_meeting_name,
      meeting_id: bbb_meeting_id,
      moderator_pw: moderator_pw,
      attendee_pw: attendee_pw
    )

    self.join_url = extract_join_url(response)
    self.running = true
    self.started_at ||= Time.current
    self.last_seen_at = Time.current
    save!
    self
  end

  def moderator_join_url
    if google?
      join_url.presence || "https://meet.google.com/new"
    else
      response = BigBlueButtonService.join_moderator(
        meeting_id: bbb_meeting_id,
        full_name: Current.user&.effective_display_name || "Moderator",
        user_id: "moderator-#{id}",
        password: moderator_pw
      )

      fresh_join_url = extract_join_url(response)
      self.join_url = fresh_join_url if fresh_join_url.present?
      self.running = true
      self.last_seen_at = Time.current
      save! if persisted?
      fresh_join_url
    end
  end

  def member_join_url(full_name = "Guest")
    if google?
      join_url.presence || "https://meet.google.com/new"
    else
      response = BigBlueButtonService.join_member(
        meeting_id: bbb_meeting_id,
        full_name: full_name,
        user_id: "attendee-#{id}",
        password: attendee_pw
      )

      extract_join_url(response)
    end
  end

  def self.current_running_for(project)
    return project.project_all_hands_meetings.none unless MeetingProvider.configured?

    if MeetingProvider.active_provider == :google
      current_running_google_for(project)
    else
      current_running_bbb_for(project)
    end
  end

  def self.current_running_bbb_for(project)
    return project.project_all_hands_meetings.none unless BigBlueButtonService.configured?

    response = BigBlueButtonService.get_all_meetings
    remote_meetings = extract_remote_meetings(response)
    project_prefix = "#{project.display_name.to_s.strip} - "

    if remote_meetings.blank?
      return project.project_all_hands_meetings.none
    end

    matching_ids = remote_meetings.filter_map do |meeting|
      next unless meeting.is_a?(Hash)

      meeting_name = meeting[:meetingName].presence || meeting["meetingName"].presence || meeting[:name].presence || meeting["name"].presence
      next unless meeting_name.to_s.start_with?(project_prefix)

      meeting[:meetingID].presence || meeting["meetingID"].presence
    end

    if matching_ids.blank?
      return project.project_all_hands_meetings.none
    end

    project.project_all_hands_meetings.where(bbb_meeting_id: matching_ids).order(created_at: :desc)
  rescue StandardError, WebMock::NetConnectNotAllowedError => e
    Rails.logger.warn("Unable to load BBB meetings for project #{project.id}: #{e.class}: #{e.message}")
    project.project_all_hands_meetings.none
  end

  def self.current_running_google_for(project)
    return project.project_all_hands_meetings.none unless GoogleMeetingService.configured?

    project_prefix = "#{project.display_name.to_s.strip} - "
    remote_events = GoogleMeetingService.get_meetings rescue []

    if remote_events.present?
      matching_remote_ids = remote_events.filter_map do |evt|
        next unless evt.is_a?(Hash)
        name = evt[:summary] || evt[:meetingName] || evt[:name]
        next unless name.to_s.start_with?(project_prefix)
        evt[:id] || evt[:meetingID]
      end

      if matching_remote_ids.present?
        db_matches = project.project_all_hands_meetings.where(
          provider: "google",
          bbb_meeting_id: matching_remote_ids
        )
        return db_matches.order(created_at: :desc) if db_matches.exists?
      end
    end

    # Return recently active running Google meetings for this project (within last 4 hours)
    project.project_all_hands_meetings
      .where(provider: "google", running: true)
      .where("started_at >= ? OR created_at >= ?", 4.hours.ago, 4.hours.ago)
      .order(created_at: :desc)
  rescue StandardError, WebMock::NetConnectNotAllowedError => e
    Rails.logger.warn("Unable to load Google meetings for project #{project.id}: #{e.class}: #{e.message}")
    project.project_all_hands_meetings.where(provider: "google", running: true).order(created_at: :desc)
  end

  private
    def project_meeting_name
      project_name = project&.display_name.to_s.strip
      base_title = title.to_s.strip
      return base_title if project_name.blank?

      "#{project_name} - #{base_title}"
    end

    def set_defaults
      chosen_provider = provider.presence || (MeetingProvider.active_provider == :google ? "google" : "bbb")
      self.provider = chosen_provider
      self.bbb_meeting_id ||= "#{chosen_provider}-meeting-#{project_id || "unknown"}-#{SecureRandom.uuid}"
      self.moderator_pw ||= SecureRandom.alphanumeric(16)
      self.attendee_pw ||= SecureRandom.alphanumeric(16)
      self.position ||= 0
    end

    def extract_join_url(response)
      return nil if response.blank?

      response[:url].presence ||
        response["url"].presence ||
        response[:location].presence ||
        response["location"].presence ||
        response.dig(:joinURL).presence ||
        response.dig(:join_url).presence
    end

    def self.extract_remote_meeting_ids(response)
      return [] if response.blank?

      raw_meetings = Array(response.dig(:meetings, :meeting)).flatten
      raw_meetings.filter_map do |meeting|
        value = meeting.is_a?(Hash) ? (meeting[:meetingID] || meeting["meetingID"]) : nil
        value.presence
      end
    end

    def self.extract_remote_meetings(response)
      return [] if response.blank?

      raw_meetings = response.dig(:meetings, :meeting) || response.dig("meetings", "meeting")
      return [] if raw_meetings.blank?

      meetings = raw_meetings.is_a?(Array) ? raw_meetings : [raw_meetings]
      meetings.filter_map { |meeting| meeting.is_a?(Hash) ? meeting : nil }
    end
end
