Rails.application.routes.draw do
  # Devise routes with OmniAuth callbacks
  devise_for :users, controllers: {
    omniauth_callbacks: 'users/omniauth_callbacks'
  }

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # User profile routes
  get '/profile', to: 'user#show', as: :user_profile
  get '/profile/edit', to: 'user#edit', as: :edit_user_profile
  patch '/profile', to: 'user#update'
  get '/profile/keys', to: 'user#show_keys', as: :show_keys_user
  post '/profile/keys', to: 'user#add_key', as: :add_key_user
  patch '/profile/keys', to: 'user#update_key', as: :update_key_user
  delete '/profile/keys', to: 'user#delete_key', as: :delete_key_user

  # API routes
  namespace :api do
    post 'relay/query_api', to: 'relay#query_api'
  end

  # Defines the root path route ("/")
  root "user#show"
end
