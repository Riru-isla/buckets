class CreateCategories < ActiveRecord::Migration[8.1]
  def change
    create_table :categories do |t|
      t.references :household, null: false, foreign_key: true
      t.string :name, null: false
      t.integer :position, null: false, default: 0
      t.datetime :archived_at

      t.timestamps
    end
    add_index :categories, "household_id, lower(name)", unique: true, where: "archived_at IS NULL",
                                                        name: "index_categories_unique_active_name"
  end
end
