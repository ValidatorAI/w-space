# frozen_string_literal: true

Rails.application.config.after_initialize do
  ProjectEventCronLoop.start!
end
