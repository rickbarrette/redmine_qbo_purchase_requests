#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

require 'rqrcode'

module RedmineQboPurchaseRequests
  # A sign of shelf labels: a PDF page (or more) with a grid of tiles, each the label's QR code, name and part number,
  # as many rows as columns (2x2, 3x3 or 4x4 a page),
  # e.g. one sign on the wall for a cabinet's supplies. Scanning a code requests that item, like a shelf label does.
  # The codes are drawn as boxes, so they print sharp at any size.
  #
  #   SignPdf.new(labels, url: ->(label) { purchase_label_scan_url(label) }, title: 'Paint booth').render
  class SignPdf
    COLUMNS = [2, 3, 4].freeze
    PAPERS = { 'letter' => 'LETTER', 'a4' => 'A4' }.freeze
    MARGIN = 12.0     # mm
    GAP = 5.0         # between tiles
    PADDING = 6.0     # inside a tile (and the QR code's quiet zone)
    NAME_LINES = 3
    BOTTOM = 4.0      # below the text

    def initialize(labels, url:, title: nil, columns: 3, paper: 'letter')
      @labels = labels
      @url = url
      @title = title.to_s.squish.presence
      @columns = COLUMNS.include?(columns.to_i) ? columns.to_i : 3
      @paper = PAPERS[paper.to_s] || PAPERS['letter']
    end

    def render
      @pdf = Redmine::Export::PDF::ITCPDF.new(current_language)
      @pdf.set_title(@title || I18n.t(:label_purchase_label_sign))
      @pdf.set_print_footer(false)
      @pdf.set_margins(MARGIN, MARGIN, MARGIN)
      @pdf.set_auto_page_break(false)
      @pdf.alias_nb_pages
      # Tiles are as tall as the longest name needs
      @name_lines = @labels.map { |label| fit_lines(label.name, name_size, text_width)[:lines].size }.max.to_i.clamp(1, NAME_LINES)
      new_page
      @labels.each_with_index { |label, index| tile(label, index) }
      @pdf.output
    end

    private

    def current_language
      ::I18n.locale.to_s
    end

    def new_page
      @pdf.add_page('P', @paper)
      @top = MARGIN
      if @title
        @pdf.SetFontStyle('B', 26)
        @pdf.set_xy(MARGIN, @top)
        @pdf.RDMCell(content_width, 12, @title, 0, 1, 'C')
        @top += 13
      end
      @pdf.SetFontStyle('', 11)
      @pdf.set_text_color(90, 90, 90)
      @pdf.set_xy(MARGIN, @top)
      @pdf.RDMCell(content_width, 6, I18n.t(:text_purchase_label_sign_info), 0, 1, 'C')
      @pdf.set_text_color(0, 0, 0)
      @top += 10
      @row = 0
    end

    def content_width
      @pdf.get_page_width - (2 * MARGIN)
    end

    def tile_width
      (content_width - ((@columns - 1) * GAP)) / @columns
    end

    def text_width
      tile_width - (2 * PADDING)
    end

    # A page's rows fill the space below the title
    def rows
      @columns
    end

    def tile_height
      ((@pdf.get_page_height - MARGIN - @top) - ((rows - 1) * GAP)) / rows
    end

    # The name (as many lines as the longest name takes) and the part number
    def text_height
      (@name_lines * line_height(name_size)) + (part_numbers? ? line_height(name_size - 2) : 0)
    end

    # As big as the tile's width and height leave room for
    def qr_size
      [tile_width - (2 * PADDING) - (@columns == 2 ? 20 : 4), tile_height - PADDING - 2 - text_height - BOTTOM].min
    end

    def name_size
      { 2 => 18, 3 => 14, 4 => 11 }[@columns]
    end

    def part_numbers?
      @part_numbers = @labels.any? { |label| label.part_number.present? } if @part_numbers.nil?
      @part_numbers
    end

    def line_height(size)
      size * 0.3528 * 1.2 # points to mm, with leading
    end

    def tile(label, index)
      column = index % @columns
      if column.zero? && index.positive?
        @row += 1
        new_page if @row >= rows
      end
      x = MARGIN + (column * (tile_width + GAP))
      y = @top + (@row * (tile_height + GAP))

      @pdf.set_draw_color(180, 180, 180)
      @pdf.set_line_width(0.3)
      @pdf.rounded_rect(x, y, tile_width, tile_height, 2.5, '1111', 'D')

      # The code and the text, in the middle of the tile
      top = y + ((tile_height - (qr_size + 2 + text_height)) / 2)
      draw_qr(@url.call(label), x + ((tile_width - qr_size) / 2), top, qr_size)

      text_y = top + qr_size + 2
      lines = fit_lines(label.name, name_size, text_width, max_lines: @name_lines)
      @pdf.SetFontStyle('B', lines[:size])
      lines[:lines].each_with_index do |line, i|
        @pdf.set_xy(x + PADDING, text_y + (i * line_height(lines[:size])))
        @pdf.RDMCell(tile_width - (2 * PADDING), line_height(lines[:size]), line, 0, 0, 'C')
      end
      return if label.part_number.blank?

      @pdf.SetFontStyle('', name_size - 2)
      @pdf.set_xy(x + PADDING, text_y + (lines[:lines].size * line_height(lines[:size])))
      @pdf.RDMCell(tile_width - (2 * PADDING), line_height(name_size - 2), label.part_number, 0, 0, 'C')
    end

    # The name in lines no wider than width, at the biggest size from size down that takes max_lines lines or fewer
    def fit_lines(text, size, width, max_lines: NAME_LINES)
      size.downto(7) do |s|
        lines = wrap(text, s, width)
        return { size: s, lines: lines } if lines && lines.size <= max_lines
      end
      { size: 7, lines: (wrap(text, 7, width, force: true) || [text]).first(max_lines) }
    end

    def wrap(text, size, width, force: false)
      @pdf.SetFontStyle('B', size)
      lines = []
      line = +''
      text.to_s.split.each do |word|
        return nil if !force && @pdf.get_string_width(word) > width

        candidate = line.empty? ? word : "#{line} #{word}"
        if @pdf.get_string_width(candidate) <= width || line.empty?
          line = candidate
        else
          lines << line
          line = word.dup
        end
      end
      lines << line unless line.empty?
      lines
    end

    # The code's dark modules as black boxes, a row's neighbours joined into one box; the quiet zone is the tile's
    def draw_qr(text, x, y, size)
      modules = RQRCode::QRCode.new(text, level: :m).modules
      count = modules.size
      cell = size / count
      # Boxes overlap a little, so no hairlines show between them when the PDF is drawn
      bleed = cell * 0.12
      @pdf.set_fill_color(0, 0, 0)
      modules.each_with_index do |row, r|
        c = 0
        while c < count
          if row[c]
            start = c
            c += 1 while c < count && row[c]
            @pdf.rect(x + (start * cell), y + (r * cell), ((c - start) * cell) + bleed, cell + bleed, 'F')
          else
            c += 1
          end
        end
      end
    end
  end
end
