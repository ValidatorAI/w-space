class AddProviderToProjectAllHandsMeetings < ActiveRecord::Migration[8.0]
  def change
    add_column :project_all_hands_meetings, :provider, :string, default: "bbb", null: false
    add_index :project_all_hands_meetings, :provider, if_not_exists: true
  end
end
