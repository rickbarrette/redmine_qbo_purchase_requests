#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

require File.expand_path('../../test_helper', __FILE__)

class VendorSyncTest < ActiveSupport::TestCase
  include PurchaseRequestsTestHelper

  def remote_vendor(id, name, active: true)
    Quickbooks::Model::Vendor.new.tap do |v|
      v.id = id.to_s
      v.display_name = name
      v.active = active
    end
  end

  def test_vendors_are_saved_and_inactive_ones_removed
    service = VendorSyncService.new
    service.send(:persist, remote_vendor(9801, 'Main Street Auto Parts'))
    service.send(:persist, remote_vendor(9802, 'Old Supplier'))
    request, = submit(vendor_id: 9802)
    assert_equal 'Main Street Auto Parts', Vendor.find(9801).name

    service.send(:persist, remote_vendor(9802, 'Old Supplier', active: false))
    assert_equal [9801], Vendor.where(id: 9800..9899).pluck(:id)
    assert_nil request.reload.vendor_id
  end

  def test_vendors_join_redmine_qbos_syncs
    listener = RedmineQboPurchaseRequests::Hooks::QboHookListener.instance
    assert_equal ['Vendor'], listener.qbo_additional_entities
    assert_equal [Vendor], listener.qbo_full_sync
  end

  def test_vendors_get_a_row_in_redmine_qbos_sync_table
    assert_includes QboSyncDispatcher.entities, Vendor
    assert_equal Vendor, QboSyncDispatcher.entity('Vendor')
    assert_equal 'Vendors', Vendor.qbo_sync_label
    assert_nil Vendor.qbo_sync_options[:sync_path]
  end
end
