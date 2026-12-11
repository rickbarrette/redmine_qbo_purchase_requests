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

class PurchaseRequestPagesTest < Redmine::IntegrationTest
  include PurchaseRequestsTestHelper

  def login(*permissions)
    allow(*permissions)
    reset!
    log_user('jsmith', 'jsmith')
  end

  def test_pages_need_view_purchase_requests
    login
    get '/purchase_requests'
    assert_response :forbidden

    login(:view_purchase_requests)
    get '/purchase_requests'
    assert_response :success
    assert_select '#top-menu a.purchase-requests'
    assert_select 'a.icon-add', 0
  end

  def test_requesting_items
    vendor = create_vendor
    item = create_item
    existing, = submit(user: User.find(3), description: 'Shop towels', quantity: 2)
    login(:view_purchase_requests, :add_purchase_requests)

    get '/purchase_requests/new'
    assert_response :success
    assert_select 'tr.purchase-request-row input.line-item-description[data-autocomplete-url=?]',
                  '/purchase_requests/autocomplete'
    assert_select 'template tr.purchase-request-row'
    assert_select 'select.vendor-field option[value=?]', vendor.id.to_s

    post '/purchase_requests', params: { rows: {
      '0' => { description: 'Brake cleaner', quantity: '6', item_id: item.id, vendor_id: vendor.id },
      '1' => { description: 'Towels', quantity: '1', request_id: existing.id },
      '2' => { description: 'Removed row', quantity: '1', _destroy: '1' },
      '3' => { description: '', quantity: '1' }
    } }
    assert_redirected_to '/purchase_requests'
    assert_equal 'Requests added: 1. Added to existing requests: 1.', flash[:notice]

    request = PurchaseRequest.find_by!(item_id: item.id)
    assert_equal [6, vendor.id, 2], [request.quantity.to_i, request.vendor_id, request.author_id]
    assert_equal 3, existing.reload.quantity
    assert_equal 2, PurchaseRequest.count
  end

  def test_an_empty_form_is_shown_again
    login(:view_purchase_requests, :add_purchase_requests)
    post '/purchase_requests', params: { rows: { '0' => { description: ' ', quantity: '1' } } }
    assert_response :unprocessable_entity
    assert_select '#flash_error', text: 'Add at least one item to request.'
  end

  def test_requesting_needs_add_purchase_requests
    login(:view_purchase_requests)
    get '/purchase_requests/new'
    assert_response :forbidden
    post '/purchase_requests', params: { rows: { '0' => { description: 'Shop towels' } } }
    assert_response :forbidden
    assert_equal 0, PurchaseRequest.count
  end

  def test_suggestions_list_open_requests_then_products
    vendor = create_vendor
    item = create_item
    create_item(id: 9802, name: 'Brake fluid', description: 'DOT 4 brake fluid', sku: 'BF-4')
    pending, = submit(description: 'Brake cleaner', item_id: item.id, quantity: 3)
    ordered, = submit(description: 'Brake pads, front')
    ordered.order!(User.find(2), vendor_id: vendor.id)
    login(:add_purchase_requests)

    get '/purchase_requests/autocomplete', params: { q: 'brake' }
    assert_response :success
    rows = response.parsed_body

    assert_equal [pending.id, nil], rows.first(2).map { |r| r['request_id'] }
    assert_equal 'Already requested: 3. Pick to add to it', rows[0]['note']
    assert_match(/\AOn order: 1/, rows[1]['note'])
    assert_equal vendor.id, rows[1]['vendor_id']
    # The product with a pending request is only suggested as that request
    assert_equal ['DOT 4 brake fluid'], rows.drop(2).map { |r| r['value'] }
  end

  def test_vendor_groups_and_ordering
    napa = create_vendor
    create_vendor(id: 9802, name: 'Fastener Supply')
    a, = submit(description: 'Brake cleaner', vendor_id: napa.id)
    b, = submit(description: 'Shop towels', vendor_id: napa.id)
    c, = submit(description: 'Zip ties')
    login(:view_purchase_requests, :manage_purchase_requests)

    get '/purchase_requests'
    assert_response :success
    assert_select '.purchase-request-group', 2
    assert_select '.purchase-request-group:first-of-type h3', text: /Main Street Auto Parts/
    assert_select '.purchase-request-group h3', text: /No vendor/
    assert_select 'input[name=?][value=?]', 'ids[]', a.id.to_s
    # Nothing starts checked: the user picks what they're ordering
    assert_select 'input[name=?][checked]', 'ids[]', 0
    assert_select 'input.purchase-request-toggle-all[checked]', 0

    post '/purchase_requests/order', params: { ids: [a.id, b.id], vendor_id: '9802' }
    assert_redirected_to '/purchase_requests'
    [a, b].each(&:reload)
    assert_equal %w[ordered ordered], [a.status, b.status]
    assert_equal [9802, 2], [a.ordered_from_id, a.ordered_by_id]
    assert_equal 'requested', c.reload.status

    get '/purchase_requests', params: { view: 'ordered' }
    assert_select '.purchase-request-group h3', text: /Fastener Supply/

    post '/purchase_requests/receive', params: { ids: [a.id] }
    assert_equal 'received', a.reload.status

    get '/purchase_requests', params: { view: 'closed' }
    assert_select 'table.purchase-requests td.description', text: 'Brake cleaner'
  end

  def test_ordered_requests_group_by_the_vendor_set_afterwards
    vendor = create_vendor
    request, = submit
    request.order!(User.find(2))
    login(:view_purchase_requests, :manage_purchase_requests)

    get "/purchase_requests/#{request.id}/edit"
    assert_select 'label', text: /Ordered from/
    patch "/purchase_requests/#{request.id}", params: { purchase_request: { description: 'Brake cleaner', vendor_id: vendor.id } }
    request.reload
    assert_equal [vendor.id, vendor.id], [request.vendor_id, request.ordered_from_id]

    # Ordered without picking where from, with the vendor set afterwards
    other, = submit(description: 'Shop towels')
    other.order!(User.find(2))
    other.update_column(:vendor_id, vendor.id)

    get '/purchase_requests', params: { view: 'ordered' }
    assert_select '.purchase-request-group', 1
    assert_select '.purchase-request-group h3', text: /Main Street Auto Parts/
  end

  def test_ordering_needs_manage_purchase_requests
    request, = submit
    login(:view_purchase_requests, :add_purchase_requests)

    get '/purchase_requests'
    assert_select 'input[name=?]', 'ids[]', 0
    post '/purchase_requests/order', params: { ids: [request.id] }
    assert_response :forbidden
    assert_equal 'requested', request.reload.status
  end

  def test_approval
    request, = submit
    require_approval
    login(:view_purchase_requests, :manage_purchase_requests)

    get '/purchase_requests'
    assert_select '.purchase-request-awaiting td.description', text: 'Brake cleaner'
    assert_select '.purchase-request-awaiting input[name=?]', 'ids[]', 0
    post '/purchase_requests/order', params: { ids: [request.id] }
    assert_equal 'requested', request.reload.status

    login(:view_purchase_requests, :approve_purchase_requests)
    post '/purchase_requests/approve', params: { ids: [request.id] }
    assert_equal 'approved', request.reload.status

    login(:view_purchase_requests, :manage_purchase_requests)
    get '/purchase_requests'
    assert_select '.purchase-request-awaiting', 0
    assert_select '.purchase-request-group input[name=?][value=?]', 'ids[]', request.id.to_s
  end

  def test_approving_is_refused_when_approval_is_off
    request, = submit
    login(:view_purchase_requests, :approve_purchase_requests)
    post '/purchase_requests/approve', params: { ids: [request.id] }
    assert_response :forbidden
  end

  def test_authors_can_cancel_their_own_pending_requests
    mine, = submit
    shared, = submit(description: 'Shop towels')
    submit(user: User.find(3), request_id: shared.id)
    theirs, = submit(user: User.find(3), description: 'Zip ties')
    login(:view_purchase_requests, :add_purchase_requests)

    get "/purchase_requests/#{mine.id}"
    assert_select 'a.icon-cancel'
    post "/purchase_requests/#{mine.id}/cancel"
    assert_equal 'cancelled', mine.reload.status

    [shared, theirs].each do |request|
      get "/purchase_requests/#{request.id}"
      assert_select 'a.icon-cancel', 0
      post "/purchase_requests/#{request.id}/cancel"
      assert_response :forbidden
      assert_equal 'requested', request.reload.status
    end
  end

  def test_show_and_edit
    vendor = create_vendor
    request, = submit(quantity: 2)
    submit(user: User.find(3), request_id: request.id, quantity: 1)
    login(:view_purchase_requests, :manage_purchase_requests)

    get "/purchase_requests/#{request.id}"
    assert_response :success
    assert_select 'table.purchase-request-additions tr', 2
    assert_select 'a.icon-edit'
    assert_select 'a.icon-close'

    patch "/purchase_requests/#{request.id}", params: { purchase_request: { description: 'Brake cleaner, 14 oz',
                                                                             vendor_id: vendor.id, status: 'received' } }
    assert_redirected_to "/purchase_requests/#{request.id}"
    request.reload
    assert_equal ['Brake cleaner, 14 oz', vendor.id, 'requested'], [request.description, request.vendor_id, request.status]

    post "/purchase_requests/#{request.id}/deny"
    assert_equal 'denied', request.reload.status
  end
end
