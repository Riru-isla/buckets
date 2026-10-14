# Keep password hashing fast in tests; production uses bcrypt's default cost.
BCrypt::Engine.cost = BCrypt::Engine::MIN_COST if Rails.env.test?
