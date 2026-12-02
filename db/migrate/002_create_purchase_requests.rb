#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

class CreatePurchaseRequests < ActiveRecord::Migration[7.0]
  def change
    create_table :purchase_requests do |t|
      t.string  :description, null: false
      # Lowercase words only, to find a repeat request for the same thing
      t.string  :normalized_description, null: false
      # A QuickBooks product/service (redmine_qbo's items), when picked from the suggestions
      t.integer :item_id
      # The total of everyone's requested quantities (purchase_request_additions)
      t.decimal :quantity, precision: 15, scale: 4, null: false, default: 0
      # requested, approved, ordered, received, denied or cancelled
      t.string  :status, null: false, default: 'requested'
      # Where to buy it (a suggestion until it's ordered)
      t.integer :vendor_id
      t.integer :author_id, null: false
      t.integer :approved_by_id
      t.datetime :approved_at
      t.integer :ordered_by_id
      # Where it was bought
      t.integer :ordered_from_id
      t.datetime :ordered_at
      t.integer :received_by_id
      t.datetime :received_at
      # Who denied or cancelled it
      t.integer :closed_by_id
      t.datetime :closed_at
      t.timestamps
    end
    add_index :purchase_requests, [:status, :item_id]
    add_index :purchase_requests, [:status, :normalized_description]
    add_index :purchase_requests, :vendor_id
    add_index :purchase_requests, :ordered_from_id
  end
end
