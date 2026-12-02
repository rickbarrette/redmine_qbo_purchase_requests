#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

class PurchaseRequestsController < ApplicationController
  self.main_menu = false
  menu_item :purchase_requests

  before_action :authorize_global
  before_action :find_request, only: [:show, :edit, :update, :deny, :cancel]
  before_action :find_requests, only: [:order, :receive, :approve]

  helper :purchase_requests
  include PurchaseRequestsHelper

  VIEWS = %w[open ordered closed].freeze
  SUGGESTIONS = 20

  # Open (to approve and to order, by vendor), On order (by vendor) and History
  def index
    @view = VIEWS.include?(params[:view]) ? params[:view] : 'open'
    @approval_required = RedmineQboPurchaseRequests.approval_required?
    @counts = {
      'open' => PurchaseRequest.pending.count,
      'ordered' => PurchaseRequest.ordered.count
    }
    @vendors = Vendor.active.sorted.to_a

    case @view
    when 'open'
      scope = PurchaseRequest.pending.includes(:vendor, additions: :user).order(:created_at, :id)
      @awaiting = @approval_required ? scope.awaiting_approval.to_a : []
      @groups = group_by_vendor(scope.to_order.to_a, &:vendor)
    when 'ordered'
      scope = PurchaseRequest.ordered.includes(:vendor, :ordered_from, :ordered_by, additions: :user)
                             .order(:ordered_at, :id)
      @groups = group_by_vendor(scope.to_a, &:bought_from)
    else
      scope = PurchaseRequest.closed.includes(:vendor, :ordered_from, additions: :user)
                             .order(updated_at: :desc, id: :desc)
      @request_count = scope.count
      @request_pages = Paginator.new(@request_count, per_page_option, params[:page])
      @requests = scope.offset(@request_pages.offset).limit(@request_pages.per_page).to_a
    end
  end

  def show
    @additions = @purchase_request.additions.includes(:user).to_a
  end

  # The request form: line item rows, one per thing to buy
  def new
    @vendors = Vendor.active.sorted.to_a
  end

  def create
    rows = submitted_rows
    if rows.empty?
      @vendors = Vendor.active.sorted.to_a
      flash.now[:error] = l(:error_purchase_request_empty)
      return render(:new, status: :unprocessable_entity)
    end

    added = merged = 0
    rows.each do |row|
      _request, was_merged = PurchaseRequest.submit(user: User.current, **row)
      was_merged ? merged += 1 : added += 1
    end
    flash[:notice] = l(:notice_purchase_requests_submitted, added: added, merged: merged)
    redirect_to purchase_requests_path
  end

  def edit
    @vendors = vendors_with(@purchase_request.bought_from)
  end

  # Once it's ordered, the vendor picked is where it was ordered from
  def update
    attributes = params.require(:purchase_request).permit(:description, :vendor_id)
    @purchase_request.assign_attributes(attributes)
    if @purchase_request.ordered_or_received? && attributes.key?(:vendor_id)
      @purchase_request.ordered_from_id = @purchase_request.vendor_id
    end
    if @purchase_request.save
      flash[:notice] = l(:notice_successful_update)
      redirect_to purchase_request_path(@purchase_request)
    else
      @vendors = vendors_with(@purchase_request.bought_from)
      render :edit, status: :unprocessable_entity
    end
  end

  # Suggestions for the request form: open requests first (a pending one can be added to), then products/services
  def autocomplete
    term = "%#{ActiveRecord::Base.sanitize_sql_like(params[:q].to_s.strip)}%"

    requests = PurchaseRequest.where(status: PurchaseRequest::OPEN).where('description LIKE ?', term)
                              .includes(:vendor, :ordered_from).order(:description).limit(SUGGESTIONS).to_a
    pending_item_ids = requests.select(&:pending?).filter_map(&:item_id)

    items = Item.sellable.where('description LIKE :t OR name LIKE :t OR sku LIKE :t', t: term)
                .where.not(id: pending_item_ids).order(:description).limit(SUGGESTIONS).to_a
    last_vendors = PurchaseRequest.where(item_id: items.map(&:id)).where.not(ordered_from_id: nil)
                                  .order(:ordered_at, :id).pluck(:item_id, :ordered_from_id).to_h

    render json: requests.map { |r| request_suggestion(r) } + items.map { |i| item_suggestion(i, last_vendors[i.id]) }
  end

  # Marks the checked requests ordered, from the vendor picked (each one's own vendor when none is)
  def order
    done = @requests.count { |r| r.order!(User.current, vendor_id: params[:vendor_id]) }
    flash[:notice] = l(:notice_purchase_requests_ordered, count: done)
    redirect_back_or_default purchase_requests_path
  end

  def receive
    done = @requests.count { |r| r.receive!(User.current) }
    flash[:notice] = l(:notice_purchase_requests_received, count: done)
    redirect_back_or_default purchase_requests_path(view: 'ordered')
  end

  def approve
    return deny_access unless RedmineQboPurchaseRequests.approval_required?

    done = @requests.count { |r| r.approve!(User.current) }
    flash[:notice] = l(:notice_purchase_requests_approved, count: done)
    redirect_back_or_default purchase_requests_path
  end

  def deny
    if @purchase_request.deny!(User.current)
      flash[:notice] = l(:notice_purchase_request_denied)
    else
      flash[:error] = l(:error_purchase_request_not_pending)
    end
    redirect_to purchase_request_path(@purchase_request)
  end

  # Managers can cancel any open request; others only their own, before it's ordered and while no one else has
  # added to it
  def cancel
    return deny_access unless can_cancel?(@purchase_request)

    @purchase_request.cancel!(User.current)
    flash[:notice] = l(:notice_purchase_request_cancelled)
    redirect_to purchase_request_path(@purchase_request)
  end

  private

  def find_request
    @purchase_request = PurchaseRequest.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render_404
  end

  def find_requests
    @requests = PurchaseRequest.where(id: Array(params[:ids])).order(:id).to_a
    return unless @requests.empty?

    flash[:warning] = l(:warning_purchase_requests_none_checked)
    redirect_back_or_default purchase_requests_path
  end

  # Filled-in rows from the form (rows removed on the form or left blank are skipped)
  def submitted_rows
    rows = params[:rows]
    return [] unless rows.respond_to?(:each_value)

    rows.each_value.filter_map do |row|
      next unless row.respond_to?(:[])
      next if row[:_destroy].to_s == '1' || row[:description].to_s.strip.empty?

      quantity = row[:quantity].to_s.strip.empty? ? 1 : row[:quantity].to_d
      next unless quantity.positive?

      { description: row[:description].to_s.strip.first(255), quantity: quantity, item_id: row[:item_id].presence,
        vendor_id: row[:vendor_id].presence, request_id: row[:request_id].presence }
    rescue ArgumentError
      nil
    end
  end

  # [[vendor or nil, requests]], vendors by name and no vendor last
  def group_by_vendor(requests, &vendor)
    requests.group_by(&vendor).sort_by { |v, _| v ? [0, v.name.downcase] : [1, ''] }
  end

  # The active vendors, plus the request's own if it's gone inactive
  def vendors_with(vendor)
    vendors = Vendor.active.sorted.to_a
    vendor && !vendors.include?(vendor) ? vendors + [vendor] : vendors
  end

  def request_suggestion(request)
    if request.pending?
      { value: request.description, name: request.description, id: request.item_id, request_id: request.id,
        vendor_id: request.vendor_id,
        note: l(:text_purchase_request_suggestion_pending, quantity: format_quantity(request.quantity)) }
    else
      { value: request.description, name: request.description, id: request.item_id,
        vendor_id: request.ordered_from_id,
        note: l(:text_purchase_request_suggestion_ordered, quantity: format_quantity(request.quantity),
                                                          date: format_date(request.ordered_at)) }
    end
  end

  def item_suggestion(item, vendor_id)
    { value: item.description.presence || item.name, name: item.name, sku: item.sku,
      description: item.description, id: item.id, vendor_id: vendor_id }
  end
end
