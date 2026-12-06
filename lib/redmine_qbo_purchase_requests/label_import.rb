#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

require 'csv'

module RedmineQboPurchaseRequests
  # Shelf labels from a CSV file, e.g. for things that aren't QuickBooks products/services. One label a row:
  # name (required), part number, vendor (a QuickBooks vendor's name) and quantity per scan (1 when blank). Headers are
  # matched loosely (Part #, SKU, Qty, ...), and the separator (comma, semicolon or tab) and encoding (UTF-8, or
  # Excel's Windows-1252) are worked out.
  #
  # Rows are checked first (#rows: each with its label, status and notes) so they can be shown before anything is
  # saved; #save makes the new ones. A row whose name and part number are already a label is skipped, so the same file
  # can be imported again. A part number that's a QuickBooks product/service's SKU links the label to it.
  class LabelImport
    MAX_BYTES = 1.megabyte
    MAX_ROWS = 500
    HEADERS = {
      name: %w[name description item label],
      part_number: %w[part_number partnumber part_no part sku number pn mpn],
      vendor: %w[vendor supplier ordered_from],
      quantity: %w[quantity qty quantity_per_scan per_scan amount]
    }.freeze
    TEMPLATE = [%w[Name Part\ number Vendor Quantity], ['Shop towels', 'ST-200', '', '1'],
                ['Nitrile gloves, large (box of 100)', 'NG-L-100', '', '2']].freeze

    Row = Struct.new(:line, :label, :status, :notes, keyword_init: true) do
      def new?
        status == :new
      end
    end

    attr_reader :error

    def self.template
      CSV.generate { |csv| TEMPLATE.each { |row| csv << row } }
    end

    def initialize(text)
      @text = text.to_s
    end

    def valid?
      rows
      @error.nil?
    end

    # Each data row as a Row: status :new (it'll be made), :exists (skipped) or :invalid (skipped, notes say why)
    def rows
      @rows ||= parse
    end

    def new_rows
      rows.select(&:new?)
    end

    # Makes the new rows' labels; returns them
    def save(author)
      PurchaseLabel.transaction do
        new_rows.map do |row|
          row.label.author = author
          row.label.save!
          row.label
        end
      end
    end

    private

    def parse
      text = decode(@text)
      return fail_with(:error_purchase_label_import_empty) if text.strip.empty?
      return fail_with(:error_purchase_label_import_too_big) if @text.bytesize > MAX_BYTES

      table = CSV.parse(text, col_sep: separator(text), skip_blanks: true)
      columns = header_columns(table.first)
      return fail_with(:error_purchase_label_import_no_name) unless columns[:name]

      data = table.drop(1).reject { |cells| cells.compact.all? { |c| c.strip.empty? } }
      return fail_with(:error_purchase_label_import_too_many, count: MAX_ROWS) if data.size > MAX_ROWS

      seen = existing_keys
      data.each_with_index.map { |cells, i| row(cells, columns, i + 2, seen) }
    rescue CSV::MalformedCSVError => e
      fail_with(:error_purchase_label_import_malformed, message: e.message)
    end

    def fail_with(key, **options)
      @error = I18n.t(key, **options)
      []
    end

    # UTF-8 (without a byte order mark), else Windows-1252, which Excel saves on Windows
    def decode(text)
      text = text.dup.force_encoding('UTF-8').delete_prefix("\uFEFF")
      text.valid_encoding? ? text : text.force_encoding('Windows-1252').encode('UTF-8')
    rescue EncodingError
      text.encode('UTF-8', invalid: :replace, undef: :replace)
    end

    # The header line's most common of comma, semicolon and tab
    def separator(text)
      header = text.lines.first.to_s
      [',', ';', "\t"].max_by { |sep| header.count(sep) }
    end

    # { name: index, part_number: index, ... } from the header row
    def header_columns(header)
      Array(header).each_with_index.with_object({}) do |(cell, index), columns|
        key = cell.to_s.downcase.gsub('#', ' no ').gsub(/[^a-z0-9]+/, '_').gsub(/\A_+|_+\z/, '')
        field = HEADERS.find { |_, names| names.include?(key) }&.first
        columns[field] ||= index if field
      end
    end

    def row(cells, columns, line, seen)
      value = ->(field) { columns[field] && cells[columns[field]].to_s.squish.presence }
      notes = []
      label = PurchaseLabel.new(name: value.call(:name), part_number: value.call(:part_number))

      quantity = value.call(:quantity)
      label.quantity = quantity ? (BigDecimal(quantity, exception: false) || quantity) : 1

      if (vendor_name = value.call(:vendor))
        label.vendor = vendors[vendor_name.downcase]
        notes << I18n.t(:text_purchase_label_import_unknown_vendor, vendor: vendor_name) unless label.vendor
      end
      if label.part_number && (item = items[label.part_number.downcase])
        label.item = item
        notes << I18n.t(:text_purchase_label_import_item, item: item.name)
      end

      label.author = User.anonymous # checked now, set to the importer on save
      key = [label.name.to_s.downcase, label.part_number.to_s.downcase]
      status = if !label.valid?
                 notes.unshift(*label.errors.full_messages)
                 :invalid
               elsif seen.include?(key)
                 notes.unshift(I18n.t(:text_purchase_label_import_exists))
                 :exists
               else
                 seen << key
                 :new
               end
      Row.new(line: line, label: label, status: status, notes: notes)
    end

    def existing_keys
      PurchaseLabel.pluck(:name, :part_number).to_set { |name, part| [name.to_s.downcase, part.to_s.downcase] }
    end

    def vendors
      @vendors ||= Vendor.all.index_by { |vendor| vendor.name.to_s.downcase }
    end

    def items
      @items ||= Item.where(active: true).where.not(sku: [nil, '']).index_by { |item| item.sku.downcase }
    end
  end
end
