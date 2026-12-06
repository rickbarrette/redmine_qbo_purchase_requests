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
  # A sign of shelf labels: a PDF page (or more) of boxes the size of a shelf label (2.4in wide, as tall as the labels
  # are set to print), each laid out like the label: the QR code on the left, the name and part number beside it.
  # E.g. one sign on the wall for a cabinet's supplies. Scanning a code requests that item, like a shelf label does.
  # The codes are drawn as boxes, so they print sharp on any printer.
  #
  # As many boxes across and down as fit the page below the title: on Letter or A4, 3 across and 8 down for 1in labels.
  #
  #   SignPdf.new(labels, url: ->(label) { purchase_label_scan_url(label) }, title: 'Paint booth').render
  class SignPdf
    PAPERS = { 'letter' => 'LETTER', 'a4' => 'A4' }.freeze
    MM_PER_IN = 25.4
    TILE_WIDTH = 2.4 * MM_PER_IN # mm: a 62mm roll's label
    MARGIN = 10.0     # mm
    GAP_X = 5.0       # mm between boxes
    GAP_Y = 3.5
    PADDING = 2.0     # mm inside a box, which is also the QR code's quiet zone
    SPACING = 2.5     # mm between the code and the text
    NAME_LINES = 3
    NAME_SIZE = 16    # points: the biggest a name gets
    PART_SIZE = 10
    MIN_SIZE = 5.0    # points: the smallest a long name gets

    def initialize(labels, url:, title: nil, paper: 'letter', label_height_in: Settings.label_height_in)
      @labels = labels
      @url = url
      @title = title.to_s.squish.presence
      @paper = PAPERS[paper.to_s] || PAPERS['letter']
      @tile_height = label_height_in.to_f * MM_PER_IN
    end

    def render
      @pdf = Redmine::Export::PDF::ITCPDF.new(current_language)
      @pdf.set_title(@title || I18n.t(:label_purchase_label_sign))
      @pdf.set_print_footer(false)
      @pdf.set_margins(MARGIN, MARGIN, MARGIN)
      @pdf.set_auto_page_break(false)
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

    def columns
      @columns ||= [((content_width + GAP_X) / (TILE_WIDTH + GAP_X)).floor, 1].max
    end

    def rows
      @rows ||= [((@pdf.get_page_height - MARGIN - @top + GAP_Y) / (@tile_height + GAP_Y)).floor, 1].max
    end

    # The boxes in the middle of the page, side to side
    def left
      (@pdf.get_page_width - ((columns * TILE_WIDTH) + ((columns - 1) * GAP_X))) / 2
    end

    def qr_size
      @tile_height - (2 * PADDING)
    end

    def text_width
      TILE_WIDTH - (2 * PADDING) - qr_size - SPACING
    end

    def line_height(size)
      size * 0.3528 * 1.15 # points to mm, with leading
    end

    def tile(label, index)
      column = index % columns
      if column.zero? && index.positive?
        @row += 1
        new_page if @row >= rows
      end
      x = left + (column * (TILE_WIDTH + GAP_X))
      y = @top + (@row * (@tile_height + GAP_Y))

      # A light outline, as if the label were stuck on
      @pdf.set_draw_color(180, 180, 180)
      @pdf.set_line_width(0.25)
      @pdf.rounded_rect(x, y, TILE_WIDTH, @tile_height, 2.0, '1111', 'D')

      draw_qr(@url.call(label), x + PADDING, y + PADDING, qr_size)

      # The name and the part number beside the code, in the middle from top to bottom
      text_x = x + PADDING + qr_size + SPACING
      part = part_fit(label.part_number)
      part_height = part ? line_height(part) : 0
      lines = fit_lines(label.name, text_width, height: qr_size - part_height)
      name_height = lines[:lines].size * line_height(lines[:size])
      text_y = y + ((@tile_height - name_height - part_height) / 2)

      @pdf.SetFontStyle('B', lines[:size])
      lines[:lines].each_with_index do |line, i|
        @pdf.set_xy(text_x, text_y + (i * line_height(lines[:size])))
        @pdf.RDMCell(text_width, line_height(lines[:size]), line, 0, 0, 'L')
      end
      return unless part

      @pdf.SetFontStyle('', part)
      @pdf.set_xy(text_x, text_y + name_height)
      @pdf.RDMCell(text_width, part_height, label.part_number, 0, 0, 'L')
    end

    # The part number's type size: smaller for a long one, to stay inside the box
    def part_fit(part_number)
      return if part_number.blank?

      size = PART_SIZE.to_f
      @pdf.SetFontStyle('', size)
      while size > MIN_SIZE && @pdf.get_string_width(part_number) > text_width
        size -= 0.5
        @pdf.SetFontStyle('', size)
      end
      size
    end

    # The name in lines no wider than width, at the biggest size from NAME_SIZE down that takes NAME_LINES lines or
    # fewer and fits the height; a name that won't fit even at MIN_SIZE has its long words broken
    def fit_lines(text, width, height:, max_lines: NAME_LINES)
      size = NAME_SIZE.to_f
      while size >= MIN_SIZE
        lines = wrap(text, size, width)
        return { size: size, lines: lines } if lines && lines.size <= max_lines && lines.size * line_height(size) <= height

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

    # The code's dark modules as black boxes, a row's neighbours joined into one box; the quiet zone is the box's padding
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
