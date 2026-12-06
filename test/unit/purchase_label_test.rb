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

class PurchaseLabelTest < ActiveSupport::TestCase
  include PurchaseRequestsTestHelper

  def setup
    PurchaseLabel.delete_all
    @tech = User.find(2)
  end

  def label(**attributes)
    PurchaseLabel.create!({ name: 'Brake cleaner', part_number: 'BC-14', quantity: 2, author: @tech }.merge(attributes))
  end

  def test_validations_and_description
    assert_not PurchaseLabel.new(name: ' ', author: @tech).valid?
    assert_not PurchaseLabel.new(name: 'X', quantity: 0, author: @tech).valid?
    assert_equal 'Brake cleaner (BC-14)', label.description
    assert_equal 'Shop towels', label(name: '  Shop   towels ', part_number: ' ').description
  end

  def test_a_label_for_a_product_gets_its_sku_as_part_number
    item = create_item
    assert_equal 'BC-14', label(item_id: item.id, part_number: '').part_number
    assert_equal 'X-1', label(item_id: item.id, part_number: 'X-1').part_number
  end

  def test_a_scan_requests_its_quantity_from_its_vendor
    vendor = create_vendor
    item = create_item
    shelf = label(item_id: item.id, vendor_id: vendor.id)

    addition, repeat = shelf.request_for(@tech)
    assert_not repeat
    request = addition.purchase_request
    assert_equal ['Brake cleaner (BC-14)', item.id, vendor.id, 2], [request.description, request.item_id, request.vendor_id, request.quantity.to_i]
    assert_equal shelf.id, addition.purchase_label_id
    assert shelf.reload.last_scanned_at
  end

  def test_a_scan_adds_to_the_open_request
    item = create_item
    existing, = submit(user: User.find(3), description: 'Brake cleaner', quantity: 1, item_id: item.id)
    addition, = label(item_id: item.id).request_for(@tech)
    assert_equal existing.id, addition.purchase_request_id
    assert_equal 3, existing.reload.quantity
  end

  def test_a_repeat_scan_doesnt_request_again
    shelf = label
    first, = shelf.request_for(@tech)
    again, repeat = shelf.request_for(@tech)
    assert repeat
    assert_equal first, again
    assert_equal 2, first.purchase_request.reload.quantity

    # Someone else's scan does add
    _other, repeat = shelf.request_for(User.find(3))
    assert_not repeat
    assert_equal 4, first.purchase_request.reload.quantity

    # ... and so does the same person's, later
    first.update_column(:created_at, (PurchaseLabel::REPEAT_WITHIN + 1.minute).ago)
    _later, repeat = shelf.request_for(@tech)
    assert_not repeat
    assert_equal 6, first.purchase_request.reload.quantity
  end

  def test_a_scan_after_ordering_starts_a_new_request
    shelf = label
    first, = shelf.request_for(@tech)
    first.purchase_request.order!(User.find(1))
    second, repeat = shelf.request_for(@tech)
    assert_not repeat
    assert_not_equal first.purchase_request_id, second.purchase_request_id
    assert_equal 2, shelf.on_order.sum(:quantity)
  end

  def test_changing_and_taking_back_a_scan
    shelf = label
    mine, = shelf.request_for(@tech)
    theirs, = shelf.request_for(User.find(3))
    request = mine.purchase_request

    assert request.change_addition!(mine, 5)
    assert_equal 7, request.reload.quantity
    assert_not request.change_addition!(mine, 0)

    assert request.remove_addition!(mine)
    assert_equal 2, request.reload.quantity
    # Nobody asking any more: the request goes
    assert request.remove_addition!(theirs)
    assert_not PurchaseRequest.exists?(request.id)
  end

  def test_ordered_requests_cant_be_changed
    mine, = label.request_for(@tech)
    request = mine.purchase_request
    request.order!(User.find(1))
    assert_not request.change_addition!(mine, 5)
    assert_not request.remove_addition!(mine)
    assert_equal 2, request.reload.quantity
  end

  def test_deleting_a_label_keeps_its_requests
    shelf = label
    addition, = shelf.request_for(@tech)
    shelf.destroy
    assert_nil addition.reload.purchase_label_id
  end
end
