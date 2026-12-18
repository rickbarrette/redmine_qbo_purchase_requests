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

class PurchaseLabelPagesTest < Redmine::IntegrationTest
  include PurchaseRequestsTestHelper

  JSON_HEADERS = { 'Accept' => 'application/json' }.freeze

  def login(*permissions, user: 'jsmith')
    allow(*permissions)
    reset!
    log_user(user, user)
  end

  def create_label(**attributes)
    PurchaseLabel.create!({ name: 'Brake cleaner', part_number: 'BC-14', quantity: 2, author: User.find(2) }.merge(attributes))
  end

  def test_label_pages_need_manage_purchase_labels
    login(:view_purchase_requests, :add_purchase_requests)
    get '/purchase_labels'
    assert_response :forbidden
    get '/purchase_requests'
    assert_select 'a[href="/purchase_labels"]', 0

    login(:view_purchase_requests, :manage_purchase_labels)
    get '/purchase_requests'
    assert_select 'a[href="/purchase_labels"]'
    get '/purchase_labels'
    assert_response :success
    assert_select 'p.nodata'
  end

  def test_adding_editing_and_deleting_a_label
    vendor = create_vendor
    item = create_item
    login(:manage_purchase_labels)

    get '/purchase_labels/new'
    assert_response :success
    assert_select 'input.line-item-description[data-autocomplete-url=?]', '/purchase_labels/autocomplete'
    # The script that fills in the part number and vendor from the product/service picked
    assert_select 'script[src*="purchase_labels"]'

    post '/purchase_labels', params: { purchase_label: { name: '', quantity: '1' } }
    assert_response :unprocessable_entity

    post '/purchase_labels', params: { purchase_label: { name: 'Brake cleaner', part_number: 'BC-14', item_id: item.id,
                                                         vendor_id: vendor.id, quantity: '12' } }
    label = PurchaseLabel.last
    assert_redirected_to "/purchase_labels/#{label.id}"
    assert_equal [item.id, vendor.id, 12, 2], [label.item_id, label.vendor_id, label.quantity.to_i, label.author_id]
    follow_redirect!
    # The notice links to making another, with the same vendor
    assert_select '#flash_notice', /Successful creation/
    assert_select '#flash_notice a.purchase-label-create-another[href=?]', "/purchase_labels/new?vendor_id=#{vendor.id}", text: 'Create another'

    get '/purchase_labels'
    assert_select 'tr.purchase-label td.name a', text: 'Brake cleaner'

    patch "/purchase_labels/#{label.id}", params: { purchase_label: { name: 'Brake parts cleaner' } }
    assert_redirected_to "/purchase_labels/#{label.id}"
    assert_equal 'Brake parts cleaner', label.reload.name

    delete "/purchase_labels/#{label.id}"
    assert_redirected_to '/purchase_labels'
    assert_not PurchaseLabel.exists?(label.id)
  end

  def test_create_and_add_another
    vendor = create_vendor
    login(:manage_purchase_labels)
    get '/purchase_labels/new'
    assert_select 'input[type=submit][name=continue][value=?]', 'Create and add another'

    post '/purchase_labels', params: { continue: '1', purchase_label: { name: 'Tack cloths <b>', vendor_id: vendor.id, quantity: '12' } }
    label = PurchaseLabel.last
    assert_redirected_to "/purchase_labels/new?vendor_id=#{vendor.id}"
    follow_redirect!
    # A link to the label just made (its name escaped), and a blank form with the same vendor
    assert_select '#flash_notice a[href=?]', "/purchase_labels/#{label.id}", text: 'Tack cloths <b>'
    assert_select '#purchase_label_name[value]', 0
    assert_select '#purchase_label_vendor_id option[selected][value=?]', vendor.id.to_s

    # The label's page links to a new one too
    get "/purchase_labels/#{label.id}"
    assert_select '.contextual a[href=?]', "/purchase_labels/new?vendor_id=#{vendor.id}"
  end

  def test_autocomplete_offers_products_with_their_part_number_and_vendor
    vendor = create_vendor
    item = create_item
    PurchaseRequest.stubs(:preferred_vendor_id).with(item.id).returns(vendor.id)
    login(:manage_purchase_labels)
    get '/purchase_labels/autocomplete', params: { q: 'BC-1' }
    assert_response :success
    suggestion = response.parsed_body.first
    assert_equal ['Brake cleaner', 'BC-14', item.id, vendor.id],
                 suggestion.values_at('value', 'sku', 'id', 'vendor_id')
  end

  def test_label_page_draws_the_qr_code_of_the_scan_page_at_the_host_name
    label = create_label
    with_settings host_name: 'redmine.example.com', protocol: 'https' do
      login(:manage_purchase_labels)
      get "/purchase_labels/#{label.id}"
    end
    assert_response :success
    assert_select 'canvas.purchase-label-preview[width="696"][height="230"][data-url=?][data-name=?][data-part-number=?]',
                  "https://redmine.example.com/pr/#{label.id}", 'Brake cleaner', 'BC-14'
  end

  def test_printing_a_label
    skip 'redmine_qbo_labels is not installed' unless RedmineQboPurchaseRequests.label_printing?

    label = create_label
    LabelPrinter.delete_all
    login(:manage_purchase_labels)
    get "/purchase_labels/#{label.id}"
    assert_select 'form.purchase-label-print', 0
    assert_select 'p.nodata'

    printer = LabelPrinter.new(name: 'Parts room', kind: 'label')
    printer.generate_token
    printer.save!
    get "/purchase_labels/#{label.id}"
    assert_select 'form.purchase-label-print[data-url=?]', "/purchase_labels/#{label.id}/print"

    post "/purchase_labels/#{label.id}/print", params: { image: Base64.strict_encode64(png(696, 230)), copies: '3' },
                                               headers: JSON_HEADERS
    assert_response :success
    job = LabelJob.last
    assert_equal [printer.id, 3, 'purchase_label', label.id.to_s, 'Shelf label: Brake cleaner'],
                 [job.label_printer_id, job.copies, job.source_type, job.source_id, job.title]
    assert_equal "/purchase_labels/print_jobs/#{job.id}", response.parsed_body['url']

    get response.parsed_body['url'], headers: JSON_HEADERS
    assert_equal 'queued', response.parsed_body['status']

    # A picture the label printer can't take
    post "/purchase_labels/#{label.id}/print", params: { image: Base64.strict_encode64(png(576, 230)) }, headers: JSON_HEADERS
    assert_response :unprocessable_entity
  end

  def test_a_sign_of_the_checked_labels
    labels = [create_label, create_label(name: 'Nitrile gloves, large (box of 100)', part_number: 'NG-L-100'),
              create_label(name: 'Shop towels', part_number: nil)]
    login(:view_purchase_requests)
    get '/purchase_labels/sign', params: { ids: labels.map(&:id) }
    assert_response :forbidden

    login(:manage_purchase_labels)
    get '/purchase_labels'
    # POST: a big sign's ids don't fit in a URL (Puma takes at most 10 KB of query string)
    assert_select 'form#purchase-label-sign-form[action="/purchase_labels/sign"][method=post][target="_blank"]'
    assert_select 'tr.purchase-label input[name="ids[]"]', 3
    # The live search (it only hides rows, so it isn't sent with the form)
    assert_select '.purchase-label-filter input#purchase-label-search[type=search]:not([name])'
    assert_select '.purchase-label-filter input#purchase-label-only-checked:not([name])'
    assert_select 'tr.purchase-label td.vendor', 3
    assert_select 'tr.purchase-label-no-match[hidden]'
    assert_select 'select[name=paper] option', 2
    # The PDF opens in a new tab, so the button has to keep working (no data-disable-with)
    assert_select 'fieldset.purchase-label-sign input[type=submit]:not([data-disable-with])'

    get '/purchase_labels/sign', params: { ids: [] }
    assert_redirected_to '/purchase_labels'
    assert_equal 'No labels were checked.', flash[:warning]

    %w[letter a4].each do |paper|
      post '/purchase_labels/sign', params: { ids: labels.map(&:id), title: 'Paint booth', paper: paper }
      assert_response :success
      assert_equal 'application/pdf', response.media_type
      assert response.body.start_with?('%PDF')
      assert_match 'paint-booth.pdf', response.headers['Content-Disposition']
    end
  end

  def test_printing_the_checked_labels_from_the_list
    label = create_label
    with_settings host_name: 'redmine.example.com', protocol: 'https' do
      login(:manage_purchase_labels)
      get '/purchase_labels'
    end
    assert_response :success
    assert_select 'tr.purchase-label input[name="ids[]"][data-name=?][data-part-number=?][data-url=?][data-print-url=?]',
                  'Brake cleaner', 'BC-14', "https://redmine.example.com/pr/#{label.id}", "/purchase_labels/#{label.id}/print"
    skip 'redmine_qbo_labels is not installed' unless RedmineQboPurchaseRequests.label_printing?

    LabelPrinter.delete_all
    get '/purchase_labels'
    assert_select 'fieldset.purchase-label-bulk-print p.nodata'
    assert_select '.purchase-label-bulk-print-button', 0

    ['Parts room', 'Office'].each do |name|
      printer = LabelPrinter.new(name: name, kind: 'label')
      printer.generate_token
      printer.save!
    end
    get '/purchase_labels'
    assert_select '.purchase-label-bulk-print-controls' do
      assert_select 'canvas.purchase-label-bulk-canvas[width="696"][height="230"]'
      assert_select 'select[name=printer_id] option', 2
      assert_select 'input[name=copies]'
      assert_select 'button.purchase-label-bulk-print-button'
    end
  end

  def test_a_sign_runs_onto_more_pages
    labels = Array.new(25) { |i| create_label(name: "Item #{i}") }
    pages = lambda do |count, height = 1|
      RedmineQboPurchaseRequests::SignPdf.new(labels.first(count), url: ->(l) { "https://redmine.example.com/pr/#{l.id}" },
                                                                   title: 'Paint booth', label_height_in: height)
                                         .render.scan(%r{/Type\s*/Page\b}).size
    end
    # 1in labels: 3 across, 8 down
    assert_equal 1, pages.call(24)
    assert_equal 2, pages.call(25)
    # Taller labels, fewer to a page
    assert_equal 2, pages.call(24, 1.5)
  end

  def test_importing_labels_from_a_csv_file
    create_label(name: 'Shop towels', part_number: nil)
    login(:manage_purchase_labels)
    get '/purchase_labels'
    assert_select 'a[href="/purchase_labels/new_import"]'

    get '/purchase_labels/import_template'
    assert_equal 'text/csv', response.media_type
    assert response.body.start_with?('Name,Part number,Vendor,Quantity')

    get '/purchase_labels/new_import'
    assert_response :success
    post '/purchase_labels/preview_import', params: { csv: 'Part,Qty' }
    assert_response :unprocessable_entity
    assert_select '#flash_error', /needs a Name column/

    csv = "Name,Part number,Quantity\nShop towels,,\nZip ties,ZT-8,2\nRags,,\nGloves,,lots\n"
    file = Rack::Test::UploadedFile.new(StringIO.new(csv), 'text/csv', original_filename: 'labels.csv')
    post '/purchase_labels/preview_import', params: { file: file }
    assert_response :success
    assert_select 'tr.import-new', 2
    assert_select 'tr.import-exists td.name', text: 'Shop towels'
    assert_select 'tr.import-invalid td.qty', text: 'lots'
    assert_equal 1, PurchaseLabel.count # nothing saved yet
    encoded = css_select('input[name=csv_base64]').first['value']
    assert_select 'input[type=submit][value=?]', 'Import 2 labels'

    post '/purchase_labels/import', params: { csv_base64: encoded }
    first = PurchaseLabel.find_by!(name: 'Zip ties')
    assert_redirected_to "/purchase_labels?new_from=#{first.id}"
    assert_equal 3, PurchaseLabel.count
    follow_redirect!
    # The new ones start checked, ready for a sign
    assert_select 'tr.purchase-label input[name="ids[]"][checked]', 2
  end

  def test_scanning_needs_a_login_and_add_purchase_requests
    label = create_label
    get "/pr/#{label.id}"
    assert_response :redirect
    assert_match %r{/login\?back_url=.*%2Fpr%2F#{label.id}}, response.location

    login(:view_purchase_requests)
    get "/pr/#{label.id}"
    assert_response :forbidden

    login(:add_purchase_requests)
    get "/pr/#{label.id}"
    assert_response :success
    assert_select '.purchase-label-scan[data-url=?]', "/pr/#{label.id}"
    assert_select '.purchase-label-scan-name', text: 'Brake cleaner'
    # Opening the page requests nothing: its script does
    assert_equal 0, PurchaseRequest.count
    get '/pr/999999'
    assert_response :not_found
  end

  def test_scanning_requests_it_and_can_be_changed_or_taken_back
    label = create_label
    login(:view_purchase_requests, :add_purchase_requests)

    post "/pr/#{label.id}", headers: JSON_HEADERS
    assert_response :success
    json = response.parsed_body
    addition = PurchaseRequestAddition.last
    assert_equal [false, '2', '2', true], json.values_at('repeat', 'quantity', 'total', 'pending')
    assert_equal "/pr/#{label.id}/#{addition.id}", json['url']
    assert_equal "/purchase_requests/#{addition.purchase_request_id}", json['request_url']

    # Scanning again a moment later doesn't request it again
    post "/pr/#{label.id}", headers: JSON_HEADERS
    assert response.parsed_body['repeat']
    assert_match(/already requested/, response.parsed_body['message'])
    assert_equal 1, PurchaseRequestAddition.count

    patch json['url'], params: { quantity: '5' }, headers: JSON_HEADERS
    assert_response :success
    assert_equal '5', response.parsed_body['total']

    delete json['url'], headers: JSON_HEADERS
    assert_response :success
    assert response.parsed_body['removed']
    assert_equal 0, PurchaseRequest.count
  end

  def test_only_your_own_scan_and_only_before_its_ordered
    label = create_label
    theirs, = label.request_for(User.find(3))
    login(:add_purchase_requests)
    patch "/pr/#{label.id}/#{theirs.id}", params: { quantity: '9' }, headers: JSON_HEADERS
    assert_response :not_found

    post "/pr/#{label.id}", headers: JSON_HEADERS
    mine = PurchaseRequestAddition.find(response.parsed_body['addition_id'])
    mine.purchase_request.order!(User.find(1))
    delete "/pr/#{label.id}/#{mine.id}", headers: JSON_HEADERS
    assert_response :unprocessable_entity
    assert PurchaseRequestAddition.exists?(mine.id)
  end

  def test_scanning_without_scripts
    label = create_label
    login(:view_purchase_requests, :add_purchase_requests)
    post "/pr/#{label.id}"
    assert_redirected_to '/purchase_requests'
    assert_equal 'Requested: Brake cleaner (BC-14)', flash[:notice]
  end

  private

  # A black and white PNG of this size
  def png(width, height)
    chunk = ->(type, data) { [data.bytesize].pack('N') + type + data + [Zlib.crc32(type + data)].pack('N') }
    rows = ("\x00".b + ("\x00".b * ((width + 7) / 8))) * height
    "\x89PNG\r\n\x1A\n".b + chunk.call('IHDR', [width, height, 1, 0, 0, 0, 0].pack('NNCCCCC')) +
      chunk.call('IDAT', Zlib::Deflate.deflate(rows)) + chunk.call('IEND', ''.b)
  end
end
