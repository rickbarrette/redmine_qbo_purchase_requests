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

class LabelImportTest < ActiveSupport::TestCase
  include PurchaseRequestsTestHelper

  def import(text)
    RedmineQboPurchaseRequests::LabelImport.new(text)
  end

  def test_rows_with_their_fields
    vendor = create_vendor
    csv = "Name,Part number,Vendor,Quantity\nShop towels,ST-200,main street auto parts,2\nZip ties,,,\n\n"
    rows = import(csv).rows
    assert_equal 2, rows.size
    assert_equal [:new, :new], rows.map(&:status)
    assert_equal [2, 'Shop towels', 'ST-200', vendor, 2], [rows[0].line, rows[0].label.name, rows[0].label.part_number, rows[0].label.vendor, rows[0].label.quantity.to_i]
    assert_equal ['Zip ties', nil, nil, 1], [rows[1].label.name, rows[1].label.part_number, rows[1].label.vendor, rows[1].label.quantity.to_i]
  end

  def test_loose_headers_separators_and_excel_files
    rows = import("\uFEFFQty;Part #;Description\n3;TL-242;Blue thread locker\n").rows
    assert_equal ['Blue thread locker', 'TL-242', 3], [rows[0].label.name, rows[0].label.part_number, rows[0].label.quantity.to_i]

    rows = import("Item\tSKU\nM\xE9tal polish\tMP-1\n".b).rows # Windows-1252, tab separated
    assert_equal ['Métal polish', 'MP-1'], [rows[0].label.name, rows[0].label.part_number]
  end

  def test_bad_rows_and_existing_labels_are_skipped
    PurchaseLabel.create!(name: 'Shop towels', part_number: 'ST-200', author: User.find(2))
    rows = import("name,part number,vendor,qty\nshop towels,st-200,,\n,X-1,,\nGloves,,,lots\nGrease,,Nobody Inc,\nGrease,,,\n").rows
    assert_equal [:exists, :invalid, :invalid, :new, :exists], rows.map(&:status)
    assert_match(/Name cannot be blank/, rows[1].notes.join)
    assert_match(/Quantity is not a number/, rows[2].notes.join)
    assert_match(/No vendor named "Nobody Inc"/, rows[3].notes.join)
    # The second Grease is the same as the first one in the file
    assert_match(/Already a label/, rows[4].notes.join)
  end

  def test_a_part_number_thats_a_skU_links_the_product
    item = create_item
    row = import("Name,Part number\nBrake cleaner,bc-14\n").rows.first
    assert_equal item, row.label.item
    assert_match(/QuickBooks product\/service: Brake cleaner/, row.notes.join)
  end

  def test_files_it_cant_use
    assert_equal 'Choose a CSV file, or paste one.', import('  ').tap(&:valid?).error
    assert_match(/needs a Name column/, import("Part,Qty\nX,1\n").tap(&:valid?).error)
    assert_match(/At most 500 rows/, import("Name\n" + ("x\n" * 501)).tap(&:valid?).error)
    assert_match(/can be read/, import("Name\n\"unclosed\n").tap(&:valid?).error)
  end

  def test_save_makes_the_new_labels
    PurchaseLabel.create!(name: 'Shop towels', author: User.find(2))
    labels = import("Name\nShop towels\nZip ties\nRags\n").save(User.find(2))
    assert_equal %w[Zip\ ties Rags], labels.map(&:name)
    assert_equal [2, 2], labels.map(&:author_id)
    assert_equal 3, PurchaseLabel.count
  end
end
