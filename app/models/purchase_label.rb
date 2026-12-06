#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

# A shelf label: a name, a part number and a QR code, printed on a label printer (redmine_qbo_labels) and stuck where
# the thing is kept. Scanning the code with a phone requests it (#request_for): quantity of it, from its vendor, added
# to the open request for it like any other request. It's not inventory: nothing is counted.
class PurchaseLabel < ActiveRecord::Base
  include Redmine::I18n

  # A second scan by the same person within this long doesn't request it again
  REPEAT_WITHIN = 15.minutes

  belongs_to :item, optional: true
  belongs_to :vendor, optional: true
  belongs_to :author, class_name: 'User'
  has_many :additions, class_name: 'PurchaseRequestAddition', dependent: :nullify

  validates :name, presence: true, length: { maximum: 60 }
  validates :part_number, length: { maximum: 60 }
  validates :quantity, numericality: { greater_than: 0, less_than: 100_000 }
  before_validation :normalize

  scope :sorted, -> { order(:name, :id) }

  # What the request is for: the name, with the part number when there is one
  def description
    part_number.present? ? "#{name} (#{part_number})" : name
  end

  # Requests it for user (a scan). A repeat scan by the same person, while their request from the last one is open and
  # recent, doesn't add again. Returns [addition, repeat]: the addition made, or the earlier one on a repeat.
  def request_for(user)
    transaction do
      lock!
      earlier = recent_addition_by(user)
      next [earlier, true] if earlier

      request, = PurchaseRequest.submit(user: user, description: description, quantity: quantity, item_id: item_id,
                                        vendor_id: vendor_id, purchase_label_id: id)
      update_column(:last_scanned_at, Time.current)
      [request.additions.where(user_id: user.id, purchase_label_id: id).order(:id).last, false]
    end
  end

  # The user's addition from a scan of this label within REPEAT_WITHIN, while its request hasn't been ordered
  def recent_addition_by(user)
    additions.joins(:purchase_request).merge(PurchaseRequest.pending)
             .where(user_id: user.id, created_at: REPEAT_WITHIN.ago..).order(:id).last
  end

  # What of it is already on order (not counting pending requests), for the scan page
  def on_order
    scope = PurchaseRequest.ordered
    item_id.present? ? scope.where(item_id: item_id) : scope.where(normalized_description: PurchaseRequest.normalize(description))
  end

  private

  def normalize
    self.name = name.to_s.squish
    self.part_number = part_number.to_s.squish.presence
    # A label for a product/service without a part number gets the product/service's SKU
    self.part_number ||= item&.sku.to_s.squish.presence&.first(60)
  end
end
