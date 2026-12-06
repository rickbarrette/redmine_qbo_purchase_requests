#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

require File.expand_path('../../../test/test_helper', __dir__)

module PurchaseRequestsTestHelper
  PERMISSIONS = %i[view_purchase_requests add_purchase_requests manage_purchase_requests
                   approve_purchase_requests manage_purchase_labels].freeze

  def self.included(base)
    base.include ActiveJob::TestHelper
    base.fixtures :projects, :users, :email_addresses, :members, :member_roles, :roles, :issues, :trackers,
                  :projects_trackers, :issue_statuses, :enabled_modules, :enumerations, :workflows
    base.setup do
      # Redmine's test environment runs jobs inline; queue them instead
      @saved_queue_adapter = ActiveJob::Base.queue_adapter
      ActiveJob::Base.queue_adapter = :test
      # QuickBooks' copy of products/services (their preferred vendor) is never fetched in tests
      PurchaseRequest.stubs(:preferred_vendor_id).returns(nil)
      PurchaseRequestAddition.delete_all
      PurchaseRequest.delete_all
      PurchaseLabel.delete_all
      Vendor.where(id: 9800..9899).delete_all
      Item.where(id: 9800..9899).delete_all
      Setting.plugin_redmine_qbo_purchase_requests = RedmineQboPurchaseRequests::Settings::DEFAULTS.dup
      Role.find(1).remove_permission!(*PERMISSIONS)
    end
    base.teardown { ActiveJob::Base.queue_adapter = @saved_queue_adapter }
  end

  # Gives jsmith's Manager role these permissions (and no other purchase request ones)
  def allow(*permissions)
    role = Role.find(1)
    role.remove_permission!(*PERMISSIONS)
    permissions.each { |p| role.add_permission!(p) }
    # The current user caches its roles' permissions
    User.current = User.find(User.current.id) if User.current.logged?
  end

  def require_approval(on = true)
    Setting.plugin_redmine_qbo_purchase_requests = { 'require_approval' => on ? '1' : '0' }
  end

  def create_vendor(id: 9801, name: 'Main Street Auto Parts', active: true)
    Vendor.create!(id: id, name: name, active: active)
  end

  # A product/service, without sending it to QuickBooks
  def create_item(id: 9801, name: 'Brake cleaner', description: 'Brake parts cleaner, 14 oz', sku: 'BC-14')
    item = Item.new(id: id, name: name, description: description, sku: sku, unit_price: 5)
    item.skip_qbo_push = true
    item.save!
    item
  end

  def submit(user: User.find(2), description: 'Brake cleaner', quantity: 1, **options)
    PurchaseRequest.submit(user: user, description: description, quantity: quantity, **options)
  end
end
