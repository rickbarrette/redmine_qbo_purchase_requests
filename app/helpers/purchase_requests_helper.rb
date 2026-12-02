#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

module PurchaseRequestsHelper
  # 2, 0.5 or 2.25 (no trailing zeros)
  def format_quantity(quantity)
    number_with_precision(quantity, precision: 4, strip_insignificant_zeros: true)
  end

  def can_manage_purchase_requests?
    RedmineQboPurchaseRequests.allowed?(:manage_purchase_requests)
  end

  def can_approve_purchase_requests?
    RedmineQboPurchaseRequests.approval_required? && RedmineQboPurchaseRequests.allowed?(:approve_purchase_requests)
  end

  # Managers can cancel any open request; its author only before it's ordered and while no one else has added to it
  def can_cancel?(request)
    return false if request.closed?
    return true if can_manage_purchase_requests?

    request.pending? && RedmineQboPurchaseRequests.allowed?(:add_purchase_requests) &&
      request.additions.all? { |a| a.user_id == User.current.id }
  end

  def can_deny?(request)
    request.pending? && (can_manage_purchase_requests? || can_approve_purchase_requests?)
  end

  # Who asked, with how many each when more than one person did
  def purchase_request_requesters(request)
    by_user = request.additions.group_by(&:user)
    return by_user.keys.compact.map(&:name).join(', ') if by_user.size < 2

    by_user.map { |user, adds| "#{user&.name} (#{format_quantity(adds.sum(&:quantity))})" }.join(', ')
  end

  def purchase_request_status_tag(request)
    content_tag(:span, request.status_label, class: "purchase-request-status status-#{request.status}")
  end

  def vendor_options(vendors, selected)
    options_for_select(vendors.map { |v| [v.name, v.id] }, selected)
  end
end
