Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Google OAuth routes
  get '/auth/google', to: 'user#google_auth'
  get '/auth/google/callback', to: 'user#google_callback'
  delete '/auth/logout', to: 'user#logout'

  # User routes
  get '/user', to: 'user#show', as: :user
  get '/user/edit', to: 'user#edit', as: :edit_user
  patch '/user', to: 'user#update'
  get '/user/keys', to: 'user#show_keys', as: :show_keys_user
  post '/user/keys', to: 'user#add_key', as: :add_key_user
  patch '/user/keys', to: 'user#update_key', as: :update_key_user
  delete '/user/keys', to: 'user#delete_key', as: :delete_key_user

  # API routes
  namespace :api do
    post 'relay/query_api', to: 'relay#query_api'
  end

  # Defines the root path route ("/")
  root "user#show"
end
