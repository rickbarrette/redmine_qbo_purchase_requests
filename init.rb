#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

Redmine::Plugin.register :redmine_qbo_purchase_requests do

  # About
  name 'Redmine QBO Purchase Requests plugin'
  author 'Rick Barrette'
  description 'One shop-wide list of things to buy: techs request parts and supplies, repeat requests add to the ' \
              'open one, and whoever orders works through the list grouped by QuickBooks vendor; shelf labels request ' \
              'their item when their QR code is scanned'
  version '2026.12.11'
  url 'https://github.com/rickbarrette/redmine_qbo_purchase_requests'
  author_url 'https://barrettefabrication.com'
  requires_redmine version_or_higher: '7.0.0'

  # Products/services and the QuickBooks connection live in redmine_qbo; the request form is redmine_qbo_lineitems'
  # line item rows and suggestions (2026.12.0 lets other plugins point them at their own search). Plugins load by
  # name, so both are registered by now.
  {
    redmine_qbo: ['2026.12.2', 'https://github.com/rickbarrette/redmine_qbo'],
    redmine_qbo_lineitems: ['2026.12.0', 'https://github.com/rickbarrette/redmine_qbo_lineitems']
  }.each do |plugin, (version, url)|
    begin
      requires_redmine_plugin plugin, version_or_higher: version
    rescue Redmine::PluginNotFound
      raise "Please install the #{plugin} plugin (#{url})"
    end
  end

  settings default: RedmineQboPurchaseRequests::Settings::DEFAULTS.dup, partial: 'settings/qbo_purchase_requests'

  # The list and a request's page
  permission :view_purchase_requests, { purchase_requests: [:index, :show] }, global: true
  # The request form (and its suggestions), cancelling your own requests before they're ordered, and scanning shelf
  # labels (which requests their item)
  permission :add_purchase_requests, { purchase_requests: [:new, :create, :autocomplete, :cancel],
                                       purchase_label_scans: [:show, :create, :update, :destroy] }, global: true
  # Ordering, receiving, denying and editing requests
  permission :manage_purchase_requests,
             { purchase_requests: [:edit, :update, :order, :receive, :deny, :cancel] }, global: true
  # Shelf labels: adding, editing and printing them (printing needs redmine_qbo_labels)
  permission :manage_purchase_labels,
             { purchase_labels: [:index, :new, :create, :show, :edit, :update, :destroy, :autocomplete, :print,
                                 :print_job, :sign, :new_import, :preview_import, :import,
                                 :import_template] }, global: true
  # Approving requests, when the plugin's settings require approval before ordering
  permission :approve_purchase_requests, { purchase_requests: [:approve, :deny] }, global: true

  menu :top_menu, :purchase_requests, { controller: 'purchase_requests', action: 'index' },
       caption: :label_purchase_request_plural, after: :my_page,
       if: proc { User.current.allowed_to?(:view_purchase_requests, nil, global: true) }
end

RedmineQboPurchaseRequests.setup
