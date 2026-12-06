#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

# Something to buy for the shop. Repeat requests for the same thing add their quantity to the open request
# (see .submit) instead of making another.
class PurchaseRequest < ActiveRecord::Base
  include Redmine::I18n

  STATUSES = %w[requested approved ordered received denied cancelled].freeze
  # Not ordered yet: a repeat request adds to these
  PENDING = %w[requested approved].freeze
  OPEN = %w[requested approved ordered].freeze
  CLOSED = %w[received denied cancelled].freeze

  belongs_to :item, optional: true
  belongs_to :vendor, optional: true
  belongs_to :ordered_from, class_name: 'Vendor', optional: true
  belongs_to :author, class_name: 'User'
  belongs_to :approved_by, class_name: 'User', optional: true
  belongs_to :ordered_by, class_name: 'User', optional: true
  belongs_to :received_by, class_name: 'User', optional: true
  belongs_to :closed_by, class_name: 'User', optional: true
  has_many :additions, -> { order(:created_at, :id) }, class_name: 'PurchaseRequestAddition', dependent: :delete_all

  validates :description, presence: true, length: { maximum: 255 }
  validates :status, inclusion: { in: STATUSES }
  before_validation :normalize_description

  scope :pending, -> { where(status: PENDING) }
  scope :ordered, -> { where(status: 'ordered') }
  scope :closed, -> { where(status: CLOSED) }
  scope :awaiting_approval, -> { where(status: 'requested') }
  # Ready to order: approved ones, or every pending one when approval isn't required
  scope :to_order, -> { RedmineQboPurchaseRequests.approval_required? ? where(status: 'approved') : pending }

  # Lowercase words and numbers only, so "Brake Cleaner" and "brake cleaner." are the same request
  def self.normalize(text)
    text.to_s.downcase.gsub(/[^[:alnum:]]+/, ' ').squish
  end

  # Records a request for quantity of something. It adds to the pending request the user picked (request_id),
  # or to a pending request for the same product/service or description, or else makes a new request.
  # Returns [request, merged], merged true when it added to an existing request. purchase_label_id is the shelf label it
  # was scanned from (PurchaseLabel#request_for).
  def self.submit(user:, description:, quantity:, item_id: nil, vendor_id: nil, request_id: nil, purchase_label_id: nil)
    item_id = item_id.presence && Item.find_by(id: item_id)&.id
    vendor_id = vendor_id.presence && Vendor.find_by(id: vendor_id)&.id

    transaction do
      request = pending.lock.find_by(id: request_id) if request_id.present?
      request ||= find_pending_duplicate(item_id: item_id, description: description)
      merged = request.present?

      request ||= new(description: description.to_s.squish, item_id: item_id, author: user)
      request.vendor_id ||= vendor_id || (suggested_vendor_id(item_id: item_id, description: description) unless merged)
      request.item_id ||= item_id
      request.save!
      request.additions.create!(user: user, quantity: quantity, purchase_label_id: purchase_label_id,
                                created_at: Time.current)
      request.update_quantity!
      [request, merged]
    end
  end

  # A pending request for the same product/service, or failing that the same description
  def self.find_pending_duplicate(item_id:, description:)
    (item_id.present? && pending.lock.where(item_id: item_id).order(:id).first) ||
      pending.lock.where(normalized_description: normalize(description)).order(:id).first
  end

  # Where it was last bought from, or the product/service's preferred vendor in QuickBooks
  def self.suggested_vendor_id(item_id: nil, description: nil)
    previous = where.not(ordered_from_id: nil).order(ordered_at: :desc, id: :desc)
    last = (item_id.present? && previous.where(item_id: item_id).first) ||
           previous.where(normalized_description: normalize(description)).first
    return last.ordered_from_id if last

    preferred_vendor_id(item_id)
  end

  # The QuickBooks product/service's preferred vendor, if it's one of the synced vendors
  def self.preferred_vendor_id(item_id)
    return if item_id.blank?

    id = Item.find_by(id: item_id)&.details&.pref_vendor_ref&.value
    id.present? ? Vendor.find_by(id: id)&.id : nil
  rescue StandardError => e
    Rails.logger.info "[PurchaseRequest] Could not get item #{item_id}'s preferred vendor: #{e.message}"
    nil
  end

  def pending?
    PENDING.include?(status)
  end

  # The total of what everyone asked for
  def update_quantity!
    update_column(:quantity, additions.sum(:quantity))
  end

  # Changes how many one person's ask was for, while the request hasn't been ordered
  def change_addition!(addition, quantity)
    return false unless pending? && addition.purchase_request_id == id && quantity.to_d.positive?

    transaction do
      addition.update!(quantity: quantity)
      update_quantity!
    end
    true
  end

  # Takes back one person's ask (e.g. a scan made by mistake), while the request hasn't been ordered. A request
  # nobody is asking for any more is deleted. Returns false when it can't be taken back.
  def remove_addition!(addition)
    return false unless pending? && addition.purchase_request_id == id

    transaction do
      addition.destroy!
      additions.reset
      additions.exists? ? update_quantity! : destroy!
    end
    true
  end

  def closed?
    CLOSED.include?(status)
  end

  def ordered_or_received?
    %w[ordered received].include?(status)
  end

  # Where it was bought: where it was ordered from, or its vendor when that wasn't picked
  def bought_from
    ordered_from || vendor
  end

  def orderable?
    status == 'approved' || (status == 'requested' && !RedmineQboPurchaseRequests.approval_required?)
  end

  # The people who asked for it, first asker first
  def requesters
    additions.map(&:user).compact.uniq
  end

  def approve!(user)
    return false unless status == 'requested'

    update!(status: 'approved', approved_by: user, approved_at: Time.current)
  end

  # Ordered from vendor (the suggested vendor when none is given)
  def order!(user, vendor_id: nil)
    return false unless orderable?

    vendor_id = vendor_id.presence && Vendor.find_by(id: vendor_id)&.id
    update!(status: 'ordered', ordered_by: user, ordered_at: Time.current, ordered_from_id: vendor_id || self.vendor_id)
  end

  def receive!(user)
    return false unless status == 'ordered'

    update!(status: 'received', received_by: user, received_at: Time.current)
  end

  def deny!(user)
    return false unless pending?

    update!(status: 'denied', closed_by: user, closed_at: Time.current)
  end

  def cancel!(user)
    return false if closed?

    update!(status: 'cancelled', closed_by: user, closed_at: Time.current)
  end

  def status_label
    l("label_purchase_request_status_#{status}")
  end

  private

  def normalize_description
    self.description = description.to_s.squish
    self.normalized_description = self.class.normalize(description)
  end
end
