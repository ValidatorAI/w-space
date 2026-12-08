class Users::ProjectsController < ApplicationController
  DEFAULT_CHANNEL_DEFINITIONS = {
    "specifications" => "specifications",
    "releases" => "releases"
  }.freeze

  before_action :set_company_context
  before_action :ensure_permission_to_create_projects, only: %i[ new create ]
  before_action :set_project, only: %i[ overview status all_hands knowledge knowledge_file ]
  before_action :redirect_if_project_archived, only: %i[ overview status all_hands knowledge knowledge_file ]
  before_action :ensure_all_hands_enabled, only: :all_hands

  def new
    @project = Project.new(private: false)
  end

  def create
    @project = Project.new(project_params)
    selected_member_users = selected_human_member_users
    selected_bot_users = selected_bot_member_users
    selected_project_users = (selected_member_users + selected_bot_users).uniq { |user| user.id }
    selected_channel_names = selected_default_channel_names

    if @project.name.blank?
      @project.errors.add(:name, "can't be blank")
      @selected_member_users = selected_member_users
      render :new, status: :unprocessable_entity
      return
    end

    slug = next_unique_slug(@project.short_code.presence || @project.name)
    @project.slug = slug
    @project.path = next_unique_path_for(slug)

    ActiveRecord::Base.transaction do
      @project.save!
      @project.project_users.find_or_create_by!(user: Current.user)

      project_room = @project.ensure_project_room!
      project_room.update!(private: @project.private?) if project_room.private != @project.private?
      Membership.find_or_create_by!(room: project_room, participant: Current.user)

      selected_project_users.each do |user|
        next if user == Current.user

        @project.project_users.find_or_create_by!(user: user)
        Membership.find_or_create_by!(room: project_room, participant: user)
      end

      create_default_channels!(project_room, selected_channel_names)
    end

    broadcast_sidebar_refresh_for(selected_project_users)
    group_id = SecureRandom.uuid
    OutputEvents::Recorder.record(
      event_type: "project_created",
      event_id: @project.id,
      group_id: group_id,
      actor: Current.user,
      target_type: "Project",
      data: { "slug" => @project.slug, "member_user_ids" => selected_member_users.map(&:id) }
    )
    selected_member_users.each do |user|
      OutputEvents::Recorder.record(
        event_type: "project_member_added",
        event_id: @project.id,
        group_id: group_id,
        actor: Current.user,
        target_type: "Project",
        data: { "member" => { "type" => "User", "id" => user.id } }
      )
      OutputEvents::Recorder.record(
        event_type: "project_first_joined",
        event_id: @project.id,
        group_id: group_id,
        actor: Current.user,
        target_type: "Project",
        data: { "member" => { "type" => "User", "id" => user.id } }
      )
    end
    @project.rooms.find_each do |room|
      OutputEvents::Recorder.record(
        event_type: "room_created",
        event_id: room.id,
        group_id: group_id,
        actor: Current.user,
        target_type: "Room",
        data: { "room_type" => room.type, "project_id" => @project.id, "parent_id" => room.parent_id }.compact
      )
    end

    redirect_to user_company_project_overview_path(user_id: "me", id: @project.id), notice: "Project created"
  rescue ActiveRecord::RecordInvalid
    render :new, status: :unprocessable_entity
  end

  def overview
    @project_users = @project.users.active.without_bots.ordered
    @ai_teammates = @project.users.active_bots.ordered
    @project_rooms = @project.rooms.without_directs.order(:name)
    @open_attention_items = @project.attention_items.open_items.company_home_ordered
    @attention_items = @open_attention_items
    @project_category_limit = 5
    @project_expanded_categories = Array(params[:project_expanded_categories]).compact.map(&:to_s)

    @project_items_by_category = {}
    @project_category_totals = {}
    @project_category_has_more = {}

    AttentionItem::CATEGORIES.each do |category|
      base_scope = @project.attention_items.where(category: category)
      pending_items = base_scope.where(status: :pending).company_home_ordered
      resolved_items = base_scope.where(status: [ :resolved, :dismissed ]).company_home_ordered
      items = pending_items.exists? ? pending_items : resolved_items

      total_count = items.count
      expanded = @project_expanded_categories.include?(category)
      visible_items = expanded ? items.to_a : items.limit(@project_category_limit).to_a

      @project_items_by_category[category] = visible_items
      @project_category_totals[category] = total_count
      @project_category_has_more[category] = total_count > @project_category_limit
    end

    @project_milestones = @project.project_milestones.active.ordered
    @total_rooms_count = @project_rooms.count
    @messages_count = Message.where(room_id: @project.rooms.select(:id)).count
  end

  def status
    @bottlenecks = @project.bottlenecks.active.ordered
    @todos = @project.todos.ordered
    @knowledge_items = @project.knowledge_items.active.ordered
    @project_decisions = @project.adrs.active.includes(:rooms).ordered
  end

  def all_hands
    @takeaways = @project.project_all_hands_takeaways.active.ordered
    @action_items = @project.project_all_hands_action_items.active.ordered
    @decisions = @project.project_all_hands_decisions.active.ordered
    @running_meetings = ProjectAllHandsMeeting.current_running_for(@project)
  end

  def knowledge
    @notes = @project.notes.active.ordered
    @primary_note = @notes.first
    @external_assets = @project.external_assets.active.ordered
    @adrs = @project.adrs.active.ordered
    @knowledge_activities = @project.knowledge_activities.active.ordered
    @directory_tree = ProjectKnowledge.directory_tree(@project)
  end

  def knowledge_file
    item_id = params[:item_id]
    directory_item = if item_id.present?
      @project.directory_items.find_by(id: item_id)
    end

    if directory_item&.content.present?
      filename = directory_item.name
      raw_content = directory_item.content
      rendered_html = ProjectKnowledge.render_markdown(raw_content)

      respond_to do |format|
        format.json do
          render json: {
            title: filename,
            path: directory_item.relative_path,
            raw_content: raw_content,
            rendered_html: rendered_html
          }
        end
        format.html do
          render partial: "users/projects/knowledge/file_modal_content",
                 locals: { title: filename, path: directory_item.relative_path, rendered_html: rendered_html },
                 layout: false
        end
      end
      return
    end

    target_rel = if directory_item.present?
      directory_item.file_path.presence || directory_item.relative_path
    else
      params[:path].presence
    end

    return head :not_found if target_rel.blank?

    file_path = ProjectKnowledge.safe_resolve_path(@project, target_rel)

    unless file_path && File.file?(file_path)
      head :not_found
      return
    end

    ext = File.extname(file_path).downcase
    filename = directory_item&.name.presence || File.basename(file_path)

    case ext
    when ".md", ".markdown"
      raw_content = File.read(file_path, encoding: "UTF-8")
      rendered_html = ProjectKnowledge.render_markdown(raw_content)

      respond_to do |format|
        format.json do
          render json: {
            title: filename,
            path: target_rel,
            raw_content: raw_content,
            rendered_html: rendered_html
          }
        end
        format.html do
          render partial: "users/projects/knowledge/file_modal_content",
                 locals: { title: filename, path: target_rel, rendered_html: rendered_html },
                 layout: false
        end
      end
    when ".html", ".htm"
      render file: file_path, layout: false, content_type: "text/html"
    else
      send_file file_path, disposition: "inline"
    end
  end

  private
    def redirect_if_project_archived
      return unless @project.archived?

      message = "Project is archived. Sub-items are hidden until unarchived."

      respond_to do |format|
        format.html { redirect_to root_url, alert: message }
        format.any { head :not_found }
      end
    end

    def ensure_all_hands_enabled
      return if BigBlueButtonService.configured?

      message = "All-Hands is disabled because BigBlueButton is not configured."

      respond_to do |format|
        format.html { redirect_to user_company_project_overview_path(user_id: "me", id: @project.id), alert: message }
        format.any { head :not_found }
      end
    end

    def ensure_permission_to_create_projects
      return if Current.user.administrator? || !Current.account.settings.restrict_room_creation_to_administrators?

      head :forbidden
    end

    def project_params
      params.fetch(:project, {}).permit(:name, :short_code, :description, :private, :budget_total, :budget_spent, :roadmap)
    end

    def next_unique_slug(base_value)
      base_slug = base_value.to_s.parameterize.presence || "project"
      candidate = base_slug
      suffix = 2

      while Project.exists?(slug: candidate)
        candidate = "#{base_slug}-#{suffix}"
        suffix += 1
      end

      candidate
    end

    def next_unique_path_for(slug)
      base_path = "/manual/#{slug}"
      candidate = base_path
      suffix = 2

      while Project.exists?(path: candidate)
        candidate = "#{base_path}-#{suffix}"
        suffix += 1
      end

      candidate
    end

    def set_company_context
      @account = Current.account
      @users = User.active.without_bots.ordered.limit(50)
      @selected_member_users = selected_human_member_users
      @selected_default_channel_keys = selected_default_channel_keys
      @bots = @account.allowed_bot_users
      @projects = Current.user.projects.sort_by { |project| project.display_name.to_s.downcase }.first(6)
      @rooms_count = Current.user.rooms.without_directs.active.count
      @messages_this_week = Current.user.reachable_messages.where(created_at: 1.week.ago..Time.current).count
    end

    def selected_default_channel_keys
      values = params[:default_channel_keys]
      return DEFAULT_CHANNEL_DEFINITIONS.keys if values.nil?

      Array(values)
        .filter_map { |value| value.to_s.presence }
        .select { |value| DEFAULT_CHANNEL_DEFINITIONS.key?(value) }
        .uniq
    end

    def selected_default_channel_names
      selected_default_channel_keys.map { |key| DEFAULT_CHANNEL_DEFINITIONS[key] }
    end

    def create_default_channels!(project_room, channel_names)
      channel_names.each do |channel_name|
        Rooms::Open.create_for(
          {
            name: channel_name,
            project_id: @project.id,
            parent_id: project_room.id,
            private: @project.private?
          },
          users: Current.user
        )
      end
    end

    def selected_human_member_users
      selected_ids = Array(params.fetch(:member_user_ids, [])).flatten
      ids = selected_ids.filter_map do |value|
        integer = value.to_i
        integer if integer.positive?
      end.uniq

      users = User.active.without_bots.where(id: ids).ordered.to_a
      users << Current.user unless users.any? { |user| user.id == Current.user.id }
      users.uniq { |user| user.id }
    end

    def selected_bot_member_users
      selected_ids = Array(params[:ui_bot_ids]).flatten.filter_map do |value|
        integer = value.to_i
        integer if integer.positive?
      end.uniq

      allowed_ids = Current.account.allowed_bot_user_ids
      User.active_bots.where(id: allowed_ids).where(id: selected_ids).ordered.to_a
    end

    def set_project
      @project = Current.user.projects.find_by(id: params[:id])
      raise ActiveRecord::RecordNotFound if @project.blank?
    end

    def broadcast_sidebar_refresh_for(users)
      users.uniq.each do |user|
        broadcast_replace_to user, :rooms,
          target: helpers.sidebar_refresh_dom_id(user),
          partial: "users/sidebars/refresh_signal",
          locals: { user: user, trigger: true }
      end
    end
end