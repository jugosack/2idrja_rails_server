Rails.application.routes.draw do
  get '/current_user', to: 'current_user#index'

  devise_for :users, path: '', path_names: {
                                 sign_in: 'login',
                                 sign_out: 'logout',
                                 registration: 'signup',
                                 confirmation: 'confirm'
                               },
                     controllers: {
                       sessions: 'users/sessions',
                       registrations: 'users/registrations',
                       confirmations: 'users/confirmations'
                     }

  put 'change_password', to: 'passwords#update'
  put '/edit_user', to: 'users#update'
  post '/upload_avatar', to: 'users#upload_avatar'

  post '/create_user', to: 'users#create'
  get '/users', to: 'users#index'
  delete '/users/:id', to: 'users#destroy'
  put '/admin/users/:id', to: 'users#admin_update'

  resources :courses do
    member do
      patch :upload_image # matches controller action name and HTTP verb
    end

    resources :conversations, only: [:index] do
      collection do
        post :private
      end
    end
  end

  # GET    /conversations            -> all my chats (groups + private)
  # GET    /conversations/:id        -> one chat
  # POST   /conversations/direct     -> private chat with anyone  { user_id }
  # DELETE /conversations/:id/leave  -> leave a group chat
  resources :conversations, only: %i[index show] do
    collection do
      post :direct
    end

    member do
      delete :leave
    end

    resources :messages, only: %i[index create destroy update]
  end

  # People you can message: GET /contacts?q=name
  get '/contacts', to: 'contacts#index'

  resources :instructors, only: %i[index show create update destroy]

  resources :enrollments, only: [:create]

  post '/payments/create_payment_intent', to: 'payments#create_payment_intent'
  post '/payments/confirm', to: 'payments#confirm'
  post '/payments/webhook', to: 'payments#webhook'

  get '/users/:user_id/enrolled_courses', to: 'courses#enrolled_courses'

  resources :reviews, only: %i[create index]
end
