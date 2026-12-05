#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

# A QuickBooks vendor (synced by VendorSyncService through redmine_qbo's syncs; never pushed back)
class Vendor < QboBaseModel
  has_many :purchase_requests, dependent: :nullify
  has_many :ordered_purchase_requests, class_name: 'PurchaseRequest', foreign_key: :ordered_from_id,
           dependent: :nullify

  validates_presence_of :id, :name
  self.primary_key = :id
  qbo_sync push: false, label: :label_purchase_request_vendor_plural, position: 80

  scope :active, -> { where(active: true) }
  scope :sorted, -> { order(:name) }

  def to_s
    name
  end
end
