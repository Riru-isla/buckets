Rails.application.routes.draw do
  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    namespace :v1 do
      get "health" => "health#show"

      scope :auth, module: :auth do
        post "register" => "registrations#create"
        post "login" => "sessions#create"
        post "refresh" => "sessions#refresh"
        delete "logout" => "sessions#destroy"
      end

      resource :me, only: %i[show update], controller: :me
      resource :household, only: %i[show update] do
        post :invite_code, action: :regenerate_invite_code
      end

      resources :months, only: %i[index show] do
        get :current, on: :collection
        post :close, on: :member
        post :close_preview, on: :member
        resources :allocations, only: :update, controller: :bucket_allocations
        resources :income_entries, only: :update
      end
      resources :buckets, except: %i[new edit]
      resources :income_sources, except: %i[new edit]
      resources :categories, only: %i[index create update destroy]
      resources :tags, only: %i[index create update destroy] do
        get :expenses, on: :member
      end
      resources :expenses, except: %i[new edit] do
        get :suggestion, on: :collection
        post :confirm, on: :member
      end
      resources :recurring_expenses, only: %i[index update destroy]
      resource :insights, only: :show
      get "assistant/providers" => "assistant#providers"
      post "assistant/chat" => "assistant#chat"
      resources :receipts, only: %i[index show create destroy] do
        member do
          get :photo
          post :read
          post :reject
          post :restore
        end
      end
      resources :purchases, except: %i[new edit] do
        post :payments, on: :member, action: :pay
        get :simulation, on: :member
      end
      resource :savings, only: :show, controller: :savings do
        post :movements, action: :create_movement
        resources :goals, only: %i[create update destroy], controller: :savings_goals do
          post :move, on: :member
        end
      end
    end
  end

  # The built web app (production): any other page is the app, its router takes over.
  root "spa#index"
  get "*path", to: "spa#index", format: false,
               constraints: ->(request) { !request.path.start_with?("/api/", "/rails/") && request.format.html? }
end
