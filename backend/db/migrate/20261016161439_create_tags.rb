class CreateTags < ActiveRecord::Migration[8.1]
  def change
    create_table :tags do |t|
      t.references :household, null: false, foreign_key: true
      t.string :name, null: false # stored normalized (lowercase)

      t.timestamps
    end
    add_index :tags, %i[household_id name], unique: true
  end
end
