#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

# Shelf labels (PurchaseLabel): the list, adding and editing them, and printing them on a label printer through
# redmine_qbo_labels. The browser draws the label (name, part number and the QR code of its scan page) and sends the
# picture, like redmine_qbo_tickets does; JSON is asked for with an Accept header, not a .json URL (Redmine treats
# .json as the REST API, without the session).
class PurchaseLabelsController < ApplicationController
  self.main_menu = false
  menu_item :purchase_requests

  before_action :authorize_global
  before_action :find_label, only: [:show, :edit, :update, :destroy, :print]
  before_action :find_printers, only: [:index, :show, :print]

  helper :purchase_requests
  helper_method :scan_url

  SUGGESTIONS = 20
  MAX_COPIES = 10

  # new_from: labels from this id on start checked (the ones just imported), ready for a sign or printing. The
  # checked labels can also be printed on a label printer in one go: the browser draws each one and sends it to print
  def index
    @labels = PurchaseLabel.sorted.includes(:vendor).to_a
    @checked_from = params[:new_from].to_i if params[:new_from].present?
  end

  # Importing labels from a CSV file: the form, a preview of what each row does, then making them
  def new_import; end

  def preview_import
    @csv = read_csv
    @import = RedmineQboPurchaseRequests::LabelImport.new(@csv)
    return if @import.valid?

    flash.now[:error] = @import.error
    render :new_import, status: :unprocessable_entity
  end

  def import
    import = RedmineQboPurchaseRequests::LabelImport.new(decode_csv_param)
    unless import.valid?
      flash[:error] = import.error
      return redirect_to(new_import_purchase_labels_path)
    end

    labels = import.save(User.current)
    flash[:notice] = l(:notice_purchase_labels_imported, count: labels.size)
    redirect_to purchase_labels_path(labels.any? ? { new_from: labels.map(&:id).min } : {})
  end

  # An example file with the headers the import knows
  def import_template
    send_data RedmineQboPurchaseRequests::LabelImport.template, type: 'text/csv', filename: 'shelf-labels.csv'
  end

  # vendor_id: the vendor to start with (Create and add another keeps the last label's)
  def new
    @label = PurchaseLabel.new(quantity: 1, vendor_id: params[:vendor_id].presence)
    @vendors = Vendor.active.sorted.to_a
  end

  def create
    @label = PurchaseLabel.new(label_params.merge(author: User.current))
    if @label.save
      if params[:continue]
        # Create and add another: a blank form, with the same vendor and a link to the label just made
        flash[:notice] = l(:notice_purchase_label_created, label: view_context.link_to(@label.name, purchase_label_path(@label)))
        redirect_to new_purchase_label_path(vendor_id: @label.vendor_id)
      else
        # The label's page, with a link in the notice to make another (with the same vendor)
        another = view_context.link_to(l(:label_purchase_label_create_another), new_purchase_label_path(vendor_id: @label.vendor_id),
                                       class: 'purchase-label-create-another')
        flash[:notice] = "#{ERB::Util.html_escape(l(:notice_successful_create))} #{another}"
        redirect_to purchase_label_path(@label)
      end
    else
      @vendors = Vendor.active.sorted.to_a
      render :new, status: :unprocessable_entity
    end
  end

  # The label: a preview, and printing it
  def show
    @scan_url = scan_url(@label)
  end

  def edit
    @vendors = vendors_with(@label.vendor)
  end

  def update
    if @label.update(label_params)
      flash[:notice] = l(:notice_successful_update)
      redirect_to purchase_label_path(@label)
    else
      @vendors = vendors_with(@label.vendor)
      render :edit, status: :unprocessable_entity
    end
  end

  # Labels already printed stop working: their scan page is gone
  def destroy
    @label.destroy
    flash[:notice] = l(:notice_successful_delete)
    redirect_to purchase_labels_path
  end

  # A sign of the checked labels: a PDF with each one's QR code, name and part number, to print and put up
  def sign
    ids = Array(params[:ids]).map(&:to_i)
    labels = PurchaseLabel.where(id: ids).sorted.to_a
    if labels.empty?
      flash[:warning] = l(:warning_purchase_labels_none_checked)
      return redirect_to(purchase_labels_path)
    end

    pdf = RedmineQboPurchaseRequests::SignPdf.new(labels, url: ->(label) { scan_url(label) }, title: params[:title],
                                                          paper: params[:paper]).render
    filename = "#{params[:title].to_s.parameterize.presence || 'shelf-labels'}.pdf"
    send_data pdf, type: 'application/pdf', filename: filename, disposition: 'inline'
  end

  # QuickBooks products/services for the label form
  def autocomplete
    term = "%#{ActiveRecord::Base.sanitize_sql_like(params[:q].to_s.strip)}%"
    items = Item.sellable.where('description LIKE :t OR name LIKE :t OR sku LIKE :t', t: term)
                .order(:name).limit(SUGGESTIONS).to_a
    last_vendors = PurchaseRequest.where(item_id: items.map(&:id)).where.not(ordered_from_id: nil)
                                  .order(:ordered_at, :id).pluck(:item_id, :ordered_from_id).to_h
    render json: items.map { |item|
      { value: item.name, name: item.name, sku: item.sku, description: item.description, id: item.id,
        vendor_id: last_vendors[item.id] || PurchaseRequest.preferred_vendor_id(item.id) }
    }
  end

  # Queues the picture the browser drew on the label printer picked
  def print
    printer = @printers.find { |p| p.id == params[:printer_id].to_i } || @printers.first
    return render(json: { errors: [l(:text_purchase_label_no_printers)] }, status: :unprocessable_entity) unless printer

    job = LabelJob.queue_image(printer: printer, png: decode_png(params[:image]),
                               title: "#{l(:label_purchase_label)}: #{@label.name}",
                               copies: params[:copies].to_i.clamp(1, MAX_COPIES), user: User.current,
                               source_type: 'purchase_label', source_id: @label.id)
    if job.persisted?
      render json: { url: print_job_purchase_labels_path(job_id: job.id), printer: printer.name,
                     printer_online: printer.online? }
    else
      render json: { errors: job.errors.full_messages }, status: :unprocessable_entity
    end
  end

  # A label's print job, followed by the label page: only the user's own (or any, for admins)
  def print_job
    return render_404 unless RedmineQboPurchaseRequests.label_printing?

    job = LabelJob.without_image.find_by(id: params[:job_id], source_type: 'purchase_label')
    return render_404 unless job && (job.user_id == User.current.id || User.current.admin?)

    unless job.finished?
      LabelJob.expire_lapsed
      job = LabelJob.without_image.find(job.id)
    end
    render json: { status: job.status, status_label: job.status_label, error: job.error, finished: job.finished?,
                   printer_online: job.label_printer.online? }
  end

  private

  # The uploaded file, or text pasted into the form
  def read_csv
    file = params[:file]
    text = file.respond_to?(:read) ? file.read(RedmineQboPurchaseRequests::LabelImport::MAX_BYTES + 1) : params[:csv]
    text.to_s
  end

  # The preview sends the file back base64 encoded, so its line breaks and spaces arrive as they were
  def decode_csv_param
    Base64.strict_decode64(params[:csv_base64].to_s)
  rescue ArgumentError
    ''
  end

  def find_label
    @label = PurchaseLabel.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render_404
  end

  # The active label printers, when redmine_qbo_labels (with pictures on label printers) is installed
  def find_printers
    @printers = RedmineQboPurchaseRequests.label_printing? ? LabelPrinter.active.labels.sorted.to_a : []
  end

  def label_params
    params.require(:purchase_label).permit(:name, :part_number, :item_id, :vendor_id, :quantity)
  end

  # The active vendors, plus the label's own if it's gone inactive
  def vendors_with(vendor)
    vendors = Vendor.active.sorted.to_a
    vendor && !vendors.include?(vendor) ? vendors + [vendor] : vendors
  end

  # The label's scan page, at Redmine's host name (Administration » Settings), so a label printed from inside the
  # shop's network still works on a phone anywhere
  def scan_url(label)
    options = Setting.host_name.present? ? Mailer.default_url_options : {}
    purchase_label_scan_url(label, **options)
  end

  # The canvas' picture: a data: URL (data:image/png;base64,...) or plain base64
  def decode_png(value)
    Base64.strict_decode64(value.to_s.sub(%r{\Adata:image/png;base64,}, ''))
  rescue ArgumentError
    ''
  end
end
