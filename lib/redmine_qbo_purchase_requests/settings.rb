#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

module RedmineQboPurchaseRequests
  # The plugin's settings (Administration » Plugins » Redmine QBO Purchase Requests plugin » Configure)
  module Settings
    DEFAULTS = {
      # Requests wait for someone with "Approve purchase requests" before they can be ordered
      'require_approval' => '0',
      # Shelf labels: how tall they are (inches), across a 62mm roll, counting the printer's feed at each end
      'label_height_in' => '1'
    }.freeze

    # Shelf labels are drawn at the label printer's 300 dpi; the printer adds this much blank feed at each end (dots)
    LABEL_DPI = 300
    LABEL_FEED_DOTS = 35

    def self.label_height_in
      number = Float(values['label_height_in'].to_s, exception: false) || Float(DEFAULTS['label_height_in'])
      number.clamp(0.75, 2.0)
    end

    # The shelf label picture's height in dots: the label's height less the printer's feed
    def self.label_picture_height
      (label_height_in * LABEL_DPI).floor - (2 * LABEL_FEED_DOTS)
    end

    def self.values
      DEFAULTS.merge((Setting.plugin_redmine_qbo_purchase_requests.presence || {}).to_h.stringify_keys)
    end
  end
end
