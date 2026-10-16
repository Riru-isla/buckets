module CategorySerializer
  def self.call(category)
    { id: category.id, name: category.name, position: category.position, archived: category.archived? }
  end
end
