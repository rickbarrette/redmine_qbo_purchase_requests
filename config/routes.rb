#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

RedmineApp::Application.routes.draw do

  resources :purchase_requests, except: [:destroy] do
    collection do
      # Suggestions for the request form
      get :autocomplete
      # The checked requests on the list
      post :order
      post :receive
      post :approve
    end
    member do
      post :deny
      post :cancel
    end
  end

  # Shelf labels, and printing them
  resources :purchase_labels do
    collection do
      get :autocomplete
      # POST from the list (the checked ids don't fit in a URL past ~650 labels); GET still works
      match :sign, via: [:get, :post]
      get :new_import
      post :preview_import
      post :import
      get :import_template
      get 'print_jobs/:job_id', action: :print_job, as: :print_job
    end
    member do
      post :print
    end
  end

  # What a shelf label's QR code opens (short, for a small QR code): the page, requesting it, and changing or taking
  # back the request it made
  get 'pr/:id', to: 'purchase_label_scans#show', as: :purchase_label_scan, constraints: { id: /\d+/ }
  post 'pr/:id', to: 'purchase_label_scans#create', constraints: { id: /\d+/ }
  patch 'pr/:id/:addition_id', to: 'purchase_label_scans#update', as: :purchase_label_scan_addition,
                               constraints: { id: /\d+/, addition_id: /\d+/ }
  delete 'pr/:id/:addition_id', to: 'purchase_label_scans#destroy', constraints: { id: /\d+/, addition_id: /\d+/ }

end
