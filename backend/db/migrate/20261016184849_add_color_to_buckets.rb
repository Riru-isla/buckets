class AddColorToBuckets < ActiveRecord::Migration[8.1]
  # Same order as Bucket::COLORS; existing buckets get them by position.
  PALETTE = %w[teal blue violet amber green pink orange slate].freeze

  def up
    add_column :buckets, :color, :string

    palette = PALETTE.map { connection.quote(it) }.join(", ")
    execute <<~SQL
      UPDATE buckets SET color = (ARRAY[#{palette}])[((ranked.position_rank - 1) % #{PALETTE.size}) + 1]
      FROM (
        SELECT id, ROW_NUMBER() OVER (PARTITION BY household_id ORDER BY position, id) AS position_rank
        FROM buckets
      ) ranked
      WHERE buckets.id = ranked.id
    SQL

    change_column_null :buckets, :color, false
  end

  def down
    remove_column :buckets, :color
  end
end
