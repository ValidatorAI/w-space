Rails.application.routes.draw do
  root "welcome#show"

  resource :first_run

  resource :session do
    scope module: "sessions" do
      resources :transfers, only: %i[ show update ]
    end
  end

  resource :account do
    scope module: "accounts" do
      resources :users, only: %i[ index create update destroy ] do
        member do
          patch :activate
        end
      end

      resources :bots do
        scope module: "bots" do
          resource :key, only: :update
        end
      end

      resource :join_code, only: :create
      resource :logo, only: %i[ show destroy ]
      resource :custom_styles, only: %i[ edit update ]
    end
  end

  direct :fresh_account_logo do |options|
    account = Current.account
    version = account&.logo&.attachment&.blob&.key || account&.updated_at&.to_fs(:number)
    route_for :account_logo, v: version, size: options[:size]
  end

  get "join/:join_code", to: "users#new", as: :join
  post "join/:join_code", to: "users#create"

  post "meeting", to: "all_hands#create", as: :create_meeting
  get "meeting/:id", to: "all_hands#show", as: :meeting

  resources :qr_code, only: :show

  resources :attention_items, only: %i[ update ] do
    member do
      patch :resolve
      patch :dismiss
    end
  end

  resources :approval_requests, only: %i[ show update ] do
    member do
      patch :approve
      patch :confirm
      patch :deny
      patch :cancel
    end
  end

  resources :users, only: :show do
    scope module: "users" do
      resource :avatar, only: %i[ show destroy ]
      resource :ban, only: %i[ create destroy ]

      scope defaults: { user_id: "me" } do
        resource :sidebar, only: :show
        resource :profile
        resource :settings, only: :show
        get "company/home", to: "companies#home", as: :company_home
        get "company/status", to: "companies#status", as: :company_status
        get "company/ai-admin", to: "ai_admin#index", as: :company_ai_admin
        get "company/ai-admin/general-ai-settings", to: "ai_admin#general_settings", as: :company_ai_admin_general_settings
        get "company/ai-admin/mcps", to: "ai_admin#mcps", as: :company_ai_admin_mcps_page
        get "company/ai-admin/tools", to: "ai_admin#tools", as: :company_ai_admin_tools_page
        get "company/ai-admin/skills", to: "ai_admin#skills", as: :company_ai_admin_skills_page
        post "company/ai-admin/restart-w-bridge", to: "ai_admin#restart_w_bridge", as: :company_ai_admin_restart_w_bridge
        post "company/ai-admin/reset-ai-config", to: "ai_admin#reset_ai_config_all", as: :company_ai_admin_reset_ai_config

        post "company/ai-admin/ai-settings", to: "ai_admin#create_ai_setting", as: :company_ai_admin_ai_settings
        patch "company/ai-admin/ai-settings/:id", to: "ai_admin#update_ai_setting", as: :company_ai_admin_ai_setting
        delete "company/ai-admin/ai-settings/:id", to: "ai_admin#destroy_ai_setting", as: :company_ai_admin_ai_setting_destroy

        get "company/ai-admin/mcps/new", to: "ai_admin#new_mcp", as: :company_ai_admin_new_mcp
        get "company/ai-admin/mcps/:id/edit", to: "ai_admin#edit_mcp", as: :company_ai_admin_edit_mcp
        post "company/ai-admin/mcps", to: "ai_admin#create_mcp", as: :company_ai_admin_mcps
        patch "company/ai-admin/mcps/:id", to: "ai_admin#update_mcp", as: :company_ai_admin_mcp
        delete "company/ai-admin/mcps/:id", to: "ai_admin#destroy_mcp", as: :company_ai_admin_mcp_destroy

        patch "company/ai-admin/tools/:id/toggle", to: "ai_admin#toggle_tool", as: :company_ai_admin_tool_toggle

        get "company/ai-admin/skills/new", to: "ai_admin#new_skill", as: :company_ai_admin_new_skill
        get "company/ai-admin/skills/:id/edit", to: "ai_admin#edit_skill", as: :company_ai_admin_edit_skill
        get "company/ai-admin/skills/learn", to: "ai_admin#learn_skill_page", as: :company_ai_admin_skill_learn_page
        post "company/ai-admin/skills", to: "ai_admin#create_skill", as: :company_ai_admin_skills
        patch "company/ai-admin/skills/:id", to: "ai_admin#update_skill", as: :company_ai_admin_skill
        delete "company/ai-admin/skills/:id", to: "ai_admin#destroy_skill", as: :company_ai_admin_skill_destroy
        patch "company/ai-admin/skills/:id/toggle-default", to: "ai_admin#toggle_skill_default", as: :company_ai_admin_skill_toggle_default
        post "company/ai-admin/skills/learn", to: "ai_admin#learn_skill", as: :company_ai_admin_skill_learn

        get "company/ai-admin/profiles/new", to: "ai_admin#new_profile", as: :company_ai_admin_new_profile
        post "company/ai-admin/profiles", to: "ai_admin#create_profile", as: :company_ai_admin_profiles
        get "company/ai-admin/profiles/:id", to: "ai_admin#show_profile", as: :company_ai_admin_profile
        patch "company/ai-admin/profiles/:id", to: "ai_admin#update_profile", as: :company_ai_admin_profile_update
        delete "company/ai-admin/profiles/:id", to: "ai_admin#destroy_profile", as: :company_ai_admin_profile_destroy
        post "company/ai-admin/profiles/:id/reset-ai-config", to: "ai_admin#reset_ai_config", as: :company_ai_admin_profile_reset_ai_config

        patch "company/ai-admin/profiles/:profile_id/tools/:tool_id/toggle", to: "ai_admin#toggle_profile_tool", as: :company_ai_admin_profile_tool_toggle
        patch "company/ai-admin/profiles/:profile_id/skills/:skill_id/toggle", to: "ai_admin#toggle_profile_skill", as: :company_ai_admin_profile_skill_toggle
        patch "company/ai-admin/profiles/:profile_id/mcps/:mcp_id/toggle", to: "ai_admin#toggle_profile_mcp", as: :company_ai_admin_profile_mcp_toggle
        get "company/settings", to: "companies#settings", as: :company_settings
        get "company/settings/add-user", to: "companies#add_user", as: :company_add_user
        patch "company/settings", to: "companies#update", as: :update_company_settings
        get "company/projects/new", to: "projects#new", as: :company_project_new
        post "company/projects", to: "projects#create", as: :company_projects
        get "company/projects/:id/overview", to: "projects#overview", as: :company_project_overview
        get "company/projects/:id/status", to: "projects#status", as: :company_project_status
        patch "company/projects/:project_id/todos/:id/toggle", to: "projects/todos#toggle", as: :company_project_todo_toggle
        patch "company/projects/:project_id/action_items/:id/toggle", to: "projects/action_items#toggle", as: :company_project_action_item_toggle
        get "company/projects/:id/all-hands", to: "projects#all_hands", as: :company_project_all_hands
        get "company/projects/:id/knowledge", to: "projects#knowledge", as: :company_project_knowledge
        get "company/projects/:id/knowledge/file", to: "projects#knowledge_file", as: :company_project_knowledge_file
        resources :push_subscriptions do
          scope module: "push_subscriptions" do
            resources :test_notifications, only: :create
          end
        end
      end
    end
  end

  namespace :autocompletable do
    resources :users, only: :index
  end

  direct :fresh_user_avatar do |user, options|
    route_for :user_avatar, user.avatar_token, v: user.updated_at.to_fs(:number)
  end

  resources :rooms do
    resources :messages

    post ":bot_key/messages", to: "messages/by_bots#create", as: :bot_messages

    scope module: "rooms" do
      resource :refresh, only: :show
      resource :settings, only: %i[ show update ]
      resource :involvement, only: %i[ show update ]
      resource :clear, only: :create
    end

    get "@:message_id", to: "rooms#show", as: :at_message
  end

  namespace :rooms do
    resources :opens
    resources :closeds
    resources :directs
    resources :projects, only: %i[ edit update ] do
      resource :users_settings, only: %i[ show update ], controller: "projects/users_settings"
    end
  end

  get "pooling_messages", to: "messages#last_messages", as: :pooling_messages

  resources :messages do
    scope module: "messages" do
      resources :boosts
    end
  end

  resources :searches, only: %i[ index create ] do
    post :ask, on: :collection
    delete :clear, on: :collection
  end

  resource :unfurl_link, only: :create

  get "webmanifest"    => "pwa#manifest"
  get "service-worker" => "pwa#service_worker"
  get "debug", to: "debug#show", as: :debug
  get "debug/topic/:id", to: "debug#topic", as: :debug_topic
  get "debug/message/:id", to: "debug#message", as: :debug_message
  get "debug/output_events", to: "debug#output_events", as: :debug_output_events
  get "debug/hermes_status", to: "debug#hermes_status", as: :debug_hermes_status

  if ENV.fetch("DISABLE_API_ROUTES", "true") == "false"
    namespace :api do
      get "company_status_periods/by_slug/:slug", to: "company_status_periods#by_slug", as: :by_slug_api_company_status_periods
      get "company_status_periods/by_name", to: "company_status_periods#by_name", as: :name_api_company_status_periods

      resources :rooms, only: %i[ index show create update ] do
        resources :messages, only: %i[ index show create update destroy ] do
          get :attachment, on: :member
        end
        resources :actions, only: :create
        resources :decisions, only: :create
        resources :approval_requests, only: %i[ index show create update destroy ]
        get :threads, on: :member
        get :search, on: :collection
      end

      resources :projects, only: %i[ index show create update destroy ] do
        post :ensure_room, on: :member
        resources :rooms, only: %i[ index show ] do
          resources :messages, only: %i[ index show create update destroy ] do
            get :attachment, on: :member
          end
          resources :actions, only: :create
          resources :decisions, only: :create
          resources :approval_requests, only: %i[ index show create update destroy ]
          get :threads, on: :member
          get :search, on: :collection
        end
      end

      resources :approval_requests, only: %i[ show ]

      resources :decision_rooms, only: %i[ index create ]

      resources :ai_profiles, only: %i[ index show create update destroy ] do
        post :reset_ai_config, on: :member
      end
      resources :ai_settings, only: %i[ index show create update destroy ]
      resources :mcps, only: %i[ index show create update destroy ]
      resources :tools, only: %i[ index show ] do
        patch :toggle, on: :member
      end
      resources :skills, only: %i[ index show create update destroy ] do
        patch :toggle_default, on: :member
        post :learn, on: :collection
      end
      resources :ai_profile_tools, only: %i[ index show ] do
        patch :toggle_enabled, on: :member
      end
      resources :ai_profile_skills, only: %i[ index show ] do
        patch :toggle_enabled, on: :member
      end
      resources :ai_profile_mcps, only: %i[ index show ] do
        patch :toggle_enabled, on: :member
      end

      patch "/ai_profiles/:profile_id/tools/:tool_id/enabled", to: "ai_profile_tools#toggle_enabled", as: :toggle_ai_profile_tool
      patch "/ai_profiles/:profile_id/skills/:skill_id/enabled", to: "ai_profile_skills#toggle_enabled", as: :toggle_ai_profile_skill
      patch "/ai_profiles/:profile_id/mcps/:mcp_id/enabled", to: "ai_profile_mcps#toggle_enabled", as: :toggle_ai_profile_mcp

      post "ai_admin/restart_w_bridge", to: "ai_admin#restart_w_bridge", as: :ai_admin_restart_w_bridge
      post "ai_admin/reset_ai_config", to: "ai_admin#reset_ai_config", as: :ai_admin_reset_ai_config

      resources :users, only: %i[ index show create update destroy ] do
        post :activate, on: :member
        patch :activate, on: :member
      end
      resources :directs, only: %i[ index create ]
      get "rooms/:id/members", to: "rooms#members", as: :room_members
      post "rooms/:id/members", to: "rooms#members"
      delete "rooms/:room_id/members/:user_id", to: "room_members#destroy", as: :room_member

      resources :topics, only: %i[ index show create update destroy ]
      resources :message_analysis, only: %i[ index show create update destroy ], controller: "message_analysis"
      resources :room_history_topics, only: %i[ index show create update destroy ]
      resources :room_history, only: %i[ index show create update destroy ], controller: "room_history_topics"
      resources :message_topics, only: %i[ index show create update destroy ]
      post "tasks/task_cost", to: "tasks#task_cost", as: :task_cost
      patch "tasks/task_cost", to: "tasks#task_cost"
      resources :tasks, only: %i[ index show create update destroy ] do
        get :children, on: :member
        get :parents, on: :member
      end

      resources :attention_items, only: %i[ index show create update destroy ]
      resources :file_reservations, path: "reservations", only: %i[ index show create update destroy ]
      resources :output_events, only: %i[ index show ] do
        post :redeliver, on: :member
      end
      resources :tool_cal_logs, only: %i[ index show ]
      get "health", to: "health#show", as: :api_health

      # Flat routes since message ids are globally unique; no project/room scoping required.
      resources :messages, only: %i[ index show update destroy ] do
        get :attachment, on: :member
      end

      resources :company_status_periods, only: %i[ index show create update destroy ] do
        get :current, on: :collection
      end

      resources :company_status_items, only: %i[ index show create update destroy ] do
        get :by_period, on: :collection
        get :advanced_filter, on: :collection
      end

      resources :projects, only: [] do
        resources :project_users, only: %i[ index show create destroy ], path: "users"
        get "members", to: "project_users#index", as: :project_members
        post "members", to: "project_users#create"
        delete "members/:id", to: "project_users#destroy", as: :project_member
        resources :project_all_hands_takeaways, only: %i[ index show create update destroy ]
        resources :project_all_hands_decisions, only: %i[ index show create update destroy ]
        resources :project_all_hands_action_items, only: %i[ index show create update destroy ]
        resources :project_knowledge_items, only: %i[ index show create update destroy ]
        resources :knowledge_items, only: %i[ index show create update destroy ], controller: "project_knowledge_items"
        resources :project_external_assets, only: %i[ index show create update destroy ]
        resources :external_assets, only: %i[ index show create update destroy ], controller: "project_external_assets"
        resources :project_adrs, only: %i[ index show create update destroy ]
        resources :adrs, only: %i[ index show create update destroy ], controller: "project_adrs"
        resources :project_knowledge_activities, only: %i[ index show create update destroy ]
        resources :knowledge_activities, only: %i[ index show create update destroy ], controller: "project_knowledge_activities"
        resources :project_directory_items, only: %i[ index show create update destroy ]
        resources :directory_items, only: %i[ index show create update destroy ], controller: "project_directory_items"
        resources :project_notes, only: %i[ index show create update destroy ]
        resources :notes, only: %i[ index show create update destroy ], controller: "project_notes"
        resources :project_bottlenecks, only: %i[ index show create update destroy ]
        resources :bottlenecks, only: %i[ index show create update destroy ], controller: "project_bottlenecks"
        resources :project_todos, only: %i[ index show create update destroy ]
        resources :todos, only: %i[ index show create update destroy ], controller: "project_todos"
        resources :project_milestones, only: %i[ index show create update destroy ]
        resources :milestones, only: %i[ index show create update destroy ], controller: "project_milestones"

        # Fleet Cost Tracking API (Milestone M3)
        get "/fleet_cost/costs", to: "fleet_cost#costs", as: :fleet_cost_costs
        get "/fleet_cost/agents/:agent_id", to: "fleet_cost#agent_detail", as: :fleet_cost_agent_detail
      end
    end
  end

  # Native MCP endpoints (JSON-RPC 2.0)
  post "mcp", to: "mcp#handle"
  post "action-mcp", to: "mcp#action"
  post "read-mcp", to: "mcp#read"
  post "knowledge-mcp", to: "mcp#knowledge"
  post "config-mcp", to: "mcp#config_endpoint"
  post "task-mcp", to: "mcp#task"

  get "up" => "rails/health#show", as: :rails_health_check
end
