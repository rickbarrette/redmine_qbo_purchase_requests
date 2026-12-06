#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

# What a shelf label's QR code opens on a phone. The page requests the label's item as soon as it opens (a POST from
# its script, so link previews and prefetching never request anything), and then lets the person change how many or
# take it back while the request hasn't been ordered. JSON is asked for with an Accept header.
class PurchaseLabelScansController < ApplicationController
  self.main_menu = false
  menu_item :purchase_requests

  before_action :authorize_global
  before_action :find_label
  before_action :find_addition, only: [:update, :destroy]

  helper :purchase_requests

  def show; end

  # Requests it (or finds the person's request from a scan a moment ago)
  def create
    addition, repeat = @label.request_for(User.current)
    respond_to do |format|
      format.json { render json: addition_json(addition, repeat: repeat) }
      # The page's button, without scripts
      format.html do
        flash[:notice] = "#{scan_message(addition, repeat)}: #{@label.description}"
        redirect_to(RedmineQboPurchaseRequests.allowed?(:view_purchase_requests) ? purchase_requests_path : home_path)
      end
    end
  end

  # How many
  def update
    request = @addition.purchase_request
    unless request.change_addition!(@addition, quantity_param)
      return render(json: { errors: [l(:error_purchase_label_scan_locked)] }, status: :unprocessable_entity)
    end

    render json: addition_json(@addition.reload)
  end

  # Takes it back
  def destroy
    unless @addition.purchase_request.remove_addition!(@addition)
      return render(json: { errors: [l(:error_purchase_label_scan_locked)] }, status: :unprocessable_entity)
    end

    render json: { removed: true, message: l(:text_purchase_label_scan_removed) }
  end

  private

  def find_label
    @label = PurchaseLabel.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render_404
  end

  # Only the person's own scan of this label
  def find_addition
    @addition = @label.additions.find_by(id: params[:addition_id], user_id: User.current.id)
    render_404 unless @addition
  end

  def quantity_param
    BigDecimal(params[:quantity].to_s)
  rescue ArgumentError
    0
  end

  def addition_json(addition, repeat: false)
    request = addition.purchase_request
    on_order = @label.on_order.sum(:quantity)
    {
      addition_id: addition.id, quantity: helpers.format_quantity(addition.quantity),
      total: helpers.format_quantity(request.quantity), status: request.status_label, pending: request.pending?,
      repeat: repeat, url: purchase_label_scan_addition_path(@label, addition.id),
      request_url: (purchase_request_path(request) if RedmineQboPurchaseRequests.allowed?(:view_purchase_requests)),
      message: scan_message(addition, repeat),
      vendor: request.vendor&.name,
      on_order: (l(:text_purchase_label_scan_on_order, quantity: helpers.format_quantity(on_order)) if on_order.positive?)
    }
  end

  def scan_message(addition, repeat)
    return l(:text_purchase_label_scan_requested) unless repeat

    l(:text_purchase_label_scan_repeat, time: helpers.distance_of_time_in_words(addition.created_at, Time.current))
  end
end
