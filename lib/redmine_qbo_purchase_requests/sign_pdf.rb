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
  # e.g. one sign on the wall for a cabinet's supplies. Scanning a code requests that item, like a shelf label does.
  # The codes are drawn as boxes, so they print sharp at any size.
  #
  # From 2 to 10 tiles across; as many rows as fit the page below the title, so a page is full. The more across, the
  # smaller the spacing and the type (LAYOUTS).
  #
  #   SignPdf.new(labels, url: ->(label) { purchase_label_scan_url(label) }, title: 'Paint booth', columns: 4).render
  class SignPdf
    # Tiles across => spacing (mm: gap between tiles, padding inside them, which is also the QR code's quiet zone,
    # and how much narrower than the tile the code is) and the name's type size (points)
    LAYOUTS = {
      2 => { gap: 5.0, padding: 6.0, inset: 20.0, name: 18 },
      3 => { gap: 5.0, padding: 6.0, inset: 4.0, name: 14 },
      4 => { gap: 5.0, padding: 6.0, inset: 4.0, name: 11 },
      6 => { gap: 3.0, padding: 3.0, inset: 0.0, name: 8 },
      8 => { gap: 2.0, padding: 2.0, inset: 0.0, name: 6.5 },
      10 => { gap: 2.0, padding: 1.5, inset: 0.0, name: 5.5 }
    }.freeze
    COLUMNS = LAYOUTS.keys.freeze
    PAPERS = { 'letter' => 'LETTER', 'a4' => 'A4' }.freeze
    MARGIN = 12.0     # mm
    NAME_LINES = 3
    MIN_SIZE = 4.0    # points: the smallest a long name gets
    # A code shrinks to this share of the tile's width when that fits another row on the page
    MIN_QR_SHARE = 0.75

    def initialize(labels, url:, title: nil, columns: 3, paper: 'letter')
      @labels = labels
      @url = url
      @title = title.to_s.squish.presence
      @columns = COLUMNS.include?(columns.to_i) ? columns.to_i : 3
      @layout = LAYOUTS[@columns]
      @paper = PAPERS[paper.to_s] || PAPERS['letter']
    end

    def render
      @pdf = Redmine::Export::PDF::ITCPDF.new(current_language)
      @pdf.set_title(@title || I18n.t(:label_purchase_label_sign))
      @pdf.set_print_footer(false)
      @pdf.set_margins(MARGIN, MARGIN, MARGIN)
      @pdf.set_auto_page_break(false)
      new_page
      # Tiles are as tall as the longest name needs (measured once there's a page: fonts are set up with it)
      @name_lines = @labels.map { |label| fit_lines(label.name, text_width)[:lines].size }.max.to_i.clamp(1, NAME_LINES)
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

    def gap
      @layout[:gap]
    end

    def padding
      @layout[:padding]
    end

    def name_size
      @layout[:name]
    end

    def part_size
      (name_size * 0.85).round(1)
    end

    # Between the code and the text
    def spacing
      [2.0, padding / 2].min
    end

    def content_width
      @pdf.get_page_width - (2 * MARGIN)
    end

    def available_height
      @pdf.get_page_height - MARGIN - @top
    end

    def tile_width
      (content_width - ((@columns - 1) * gap)) / @columns
    end

    def text_width
      tile_width - (2 * padding)
    end

    # The name (as many lines as the longest name takes) and the part number
    def text_height
      (@name_lines * line_height(name_size)) + (part_numbers? ? line_height(part_size) : 0)
    end

    # The code as wide as the tile allows
    def widest_qr
      tile_width - (2 * padding) - @layout[:inset]
    end

    # As many rows as fit with the codes at their smallest; the tiles then stretch to fill the page, and the codes grow
    # to fill the tiles
    def rows
      @rows ||= begin
        smallest = (2 * padding) + (widest_qr * MIN_QR_SHARE) + spacing + text_height
        [((available_height + gap) / (smallest + gap)).floor, 1].max
      end
    end

    def tile_height
      (available_height - ((rows - 1) * gap)) / rows
    end

    def qr_size
      [widest_qr, tile_height - (2 * padding) - spacing - text_height].min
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
      x = MARGIN + (column * (tile_width + gap))
      y = @top + (@row * (tile_height + gap))

      @pdf.set_draw_color(180, 180, 180)
      @pdf.set_line_width(@columns > 4 ? 0.2 : 0.3)
      @pdf.rounded_rect(x, y, tile_width, tile_height, [2.5, padding].min, '1111', 'D')

      # The code and the text, in the middle of the tile
      top = y + ((tile_height - (qr_size + spacing + text_height)) / 2)
      draw_qr(@url.call(label), x + ((tile_width - qr_size) / 2), top, qr_size)

      text_y = top + qr_size + spacing
      lines = fit_lines(label.name, text_width, max_lines: @name_lines)
      @pdf.SetFontStyle('B', lines[:size])
      lines[:lines].each_with_index do |line, i|
        @pdf.set_xy(x + padding, text_y + (i * line_height(lines[:size])))
        @pdf.RDMCell(text_width, line_height(lines[:size]), line, 0, 0, 'C')
      end
      return if label.part_number.blank?

      # A long part number gets smaller type, to stay inside the tile
      size = part_size
      @pdf.SetFontStyle('', size)
      while size > MIN_SIZE && @pdf.get_string_width(label.part_number) > text_width
        size -= 0.5
        @pdf.SetFontStyle('', size)
      end
      @pdf.set_xy(x + padding, text_y + (lines[:lines].size * line_height(lines[:size])))
      @pdf.RDMCell(text_width, line_height(part_size), label.part_number, 0, 0, 'C')
    end

    # The name in lines no wider than width, at the biggest size from the layout's down that takes max_lines lines or
    # fewer; a name that won't fit even at MIN_SIZE has its long words broken
    def fit_lines(text, width, max_lines: NAME_LINES)
      size = name_size.to_f
      while size >= MIN_SIZE
        lines = wrap(text, size, width)
        return { size: size, lines: lines } if lines && lines.size <= max_lines

        size -= 0.5
      end
      { size: MIN_SIZE, lines: (wrap(text, MIN_SIZE, width, force: true) || [text]).first(max_lines) }
    end

    def wrap(text, size, width, force: false)
      @pdf.SetFontStyle('B', size)
      words = text.to_s.split
      if force
        words = words.flat_map { |word| @pdf.get_string_width(word) > width ? break_word(word, width) : [word] }
      elsif words.any? { |word| @pdf.get_string_width(word) > width }
        return nil
      end

      lines = []
      line = +''
      words.each do |word|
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

    # A word too long for a line, in pieces that fit
    def break_word(word, width)
      word.chars.each_with_object([+'']) do |char, pieces|
        pieces << +'' if !pieces.last.empty? && @pdf.get_string_width(pieces.last + char) > width
        pieces.last << char
      end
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
