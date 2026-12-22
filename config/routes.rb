Rails.application.routes.draw do
  devise_for :users, skip: %i[registrations passwords]
  # Forgot password on the login page: employee code → reset link mailed (through krai) to the registered email
  resource :password_reset, only: %i[new create edit update], path: "forgot-password"

  authenticated :user do
    root "dashboard#index", as: :authenticated_root
    get "on-tour-today", to: "dashboard#on_tour", as: :on_tour_today
  end
  devise_scope :user do
    root "devise/sessions#new"
  end

  # Tour Plan / Tour History  (?type=local => Local Mileage Claim / History)
  resources :tours, only: %i[index new create show edit update destroy] do
    member do
      patch :cancel
      patch :submit
    end
    resource :claim, controller: "tour_claims", only: %i[new create edit update show]
  end

  # Local Mileage Claim menu – B. Local Travel form directly (as on live ESS)
  resource :local_mileage, only: %i[new create]
  # after the cutoff day: ask the COO to allow last month's local mileage claim
  resources :late_claim_requests, only: :create

  namespace :approvals do
    resources :late_claim_requests, only: :index do
      member do
        patch :approve
        patch :reject
      end
    end
    resources :tours, only: %i[index show] do
      get :done, on: :collection   # tours I have already acted on
      member do
        patch :approve
        patch :send_back, path: "return"
        patch :reject
      end
    end
    resources :claims, only: %i[index show update] do
      member do
        patch :forward
        patch :approve
        patch :send_back, path: "return"
        patch :reply
        patch :reject
        patch :under_process   # Finance: mark "Under process" and print, before Project / BLI is filled
      end
    end
  end

  # IOM / Circular – employees read the ones addressed to them (admin writes them under masters)
  resources :circulars, only: %i[index show] do
    get "attachments/:attachment_id", action: :attachment, on: :member, as: :attachment
  end

  # Payment Advice – PD Finance records the bank UTR on approved claims (single / bulk / Excel)
  resources :payment_advices, only: :index, path: "payment-advice" do
    collection do
      patch :record
      post  :import
    end
  end

  resources :notifications, only: %i[index show] do
    patch :mark_all_read, on: :collection
    patch "read_for_tour/:tour_id", on: :collection, action: :read_for_tour, as: :read_for_tour
  end

  # IT Tools – open Guest House / Help Desk / Training / GeoHub already signed in
  get "it-tools/:tool", to: "it_tools#open", as: :it_tool, constraints: { tool: /guest_house|help_desk|training|geohub|old_ess|asa_kra|apurti|leap|exam/ }

  namespace :account do
    resource :password, only: %i[edit update]
    resources :bank_accounts, only: %i[index new create edit update] do
      member do
        patch :toggle
        patch :make_primary
        get   :passbook
      end
    end
  end

  namespace :masters do
    resource :it_tool_settings, only: %i[show update], path: "it-tool-settings"
    resources :cities, only: %i[index new create edit update] do
      patch :toggle, on: :member
      collection do
        get  :export
        post :import
      end
    end
    resources :travel_modes, only: %i[index new create edit update] do
      patch :toggle, on: :member
    end
    resources :mileage_rates, only: %i[index create]
    resources :all_tours, only: :index
    resources :finance_codes, only: :index do
      collection do
        post :import
        get :template
      end
    end
    resources :claim_cutoff_rules, only: %i[index new create edit update destroy] do
      patch :km_limit, on: :collection   # local mileage KM limit (above it the employee writes why)
    end
    # No destroy: an IOM / Circular is deactivated, never deleted (its audit trail is append-only)
    # Old IOMs: Excel sheet + whole folder of files (before the :id routes so "import" is not an id)
    resource :circular_import, only: %i[new create], path: "circulars/import" do
      get :template
    end
    resources :circulars, only: %i[index new create edit update] do
      member do
        patch :toggle
        post  :notify
      end
    end
    resources :users, only: %i[index new create edit update] do
      collection do
        get  :export
        post :import
      end
    end
  end

  get "up" => "rails/health#show", as: :rails_health_check
end
