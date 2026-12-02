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

class PurchaseRequestTest < ActiveSupport::TestCase
  include PurchaseRequestsTestHelper

  def setup
    @jsmith = User.find(2)
    @dlopper = User.find(3)
  end

  def test_submit_makes_a_request_with_the_first_ask
    request, merged = submit(description: '  Shop  towels ', quantity: 2)

    assert_not merged
    assert_equal 'Shop towels', request.description
    assert_equal 'shop towels', request.normalized_description
    assert_equal 'requested', request.status
    assert_equal @jsmith, request.author
    assert_equal 2, request.reload.quantity
    assert_equal [[2, 2]], request.additions.map { |a| [a.user_id, a.quantity.to_i] }
  end

  def test_a_repeat_request_with_the_same_description_adds_to_the_pending_one
    first, = submit(description: 'Brake Cleaner', quantity: 2)
    second, merged = submit(user: @dlopper, description: 'brake cleaner.', quantity: 3)

    assert merged
    assert_equal first, second
    assert_equal 1, PurchaseRequest.count
    assert_equal 5, first.reload.quantity
    assert_equal [@jsmith, @dlopper], first.requesters
  end

  def test_a_repeat_request_for_the_same_product_adds_to_the_pending_one
    item = create_item
    first, = submit(description: 'Brake cleaner', item_id: item.id)
    second, merged = submit(user: @dlopper, description: 'Aerosol brake clean', item_id: item.id)

    assert merged
    assert_equal first, second
  end

  def test_a_picked_request_is_added_to_even_with_other_words
    first, = submit(description: 'Nitrile gloves, large')
    second, merged = submit(user: @dlopper, description: 'Gloves L', request_id: first.id)

    assert merged
    assert_equal first, second
    assert_equal 'Nitrile gloves, large', second.description
  end

  def test_ordered_requests_are_not_added_to
    first, = submit
    first.order!(@jsmith)
    second, merged = submit(user: @dlopper, request_id: first.id)

    assert_not merged
    assert_not_equal first, second
    assert_equal 1, first.reload.quantity
  end

  def test_a_merge_fills_in_a_missing_vendor_and_product_but_keeps_set_ones
    vendor = create_vendor
    other = create_vendor(id: 9802, name: 'Fastener Supply')
    item = create_item
    first, = submit
    submit(vendor_id: vendor.id, item_id: item.id)
    submit(vendor_id: other.id)

    first.reload
    assert_equal vendor, first.vendor
    assert_equal item, first.item
  end

  def test_unknown_items_and_vendors_are_ignored
    request, = submit(item_id: 123_456, vendor_id: 654_321)

    assert_nil request.item_id
    assert_nil request.vendor_id
  end

  def test_a_new_request_gets_the_vendor_it_was_last_ordered_from
    vendor = create_vendor
    old, = submit
    old.order!(@jsmith, vendor_id: vendor.id)
    old.receive!(@jsmith)

    request, = submit
    assert_equal vendor, request.vendor
  end

  def test_a_new_request_gets_the_products_preferred_vendor
    vendor = create_vendor
    item = create_item
    PurchaseRequest.stubs(:preferred_vendor_id).with(item.id).returns(vendor.id)

    request, = submit(item_id: item.id)
    assert_equal vendor, request.vendor
  end

  def test_status_changes
    vendor = create_vendor
    request, = submit
    assert_not request.receive!(@jsmith)

    assert request.order!(@jsmith, vendor_id: vendor.id)
    assert_equal 'ordered', request.status
    assert_equal @jsmith, request.ordered_by
    assert_equal vendor, request.ordered_from
    assert_not request.deny!(@jsmith)

    assert request.receive!(@dlopper)
    assert_equal 'received', request.status
    assert_equal @dlopper, request.received_by
    assert_not request.cancel!(@jsmith)
  end

  def test_ordering_without_a_vendor_uses_the_requests_vendor
    vendor = create_vendor
    request, = submit(vendor_id: vendor.id)
    request.order!(@jsmith, vendor_id: '')

    assert_equal vendor, request.ordered_from
  end

  def test_approval_is_needed_only_when_the_setting_is_on
    request, = submit
    assert request.orderable?

    request, = submit(description: 'Shop rags')
    require_approval
    assert_not request.orderable?
    assert_not request.order!(@jsmith)
    assert_equal 2, PurchaseRequest.awaiting_approval.count

    assert request.approve!(@jsmith)
    assert_equal @jsmith, request.approved_by
    assert request.orderable?
    assert_includes PurchaseRequest.to_order, request
  end

  def test_deny_and_cancel
    request, = submit
    assert request.deny!(@jsmith)
    assert_equal 'denied', request.status
    assert_equal @jsmith, request.closed_by

    other, = submit(description: 'Shop rags')
    other.order!(@jsmith)
    assert other.cancel!(@dlopper)
    assert_equal 'cancelled', other.status
  end
end
