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
    end
  end
end
