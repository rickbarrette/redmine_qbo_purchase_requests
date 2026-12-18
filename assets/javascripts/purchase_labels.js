// Shelf labels (redmine_qbo_purchase_requests)
//
// * The label page draws the label (name, part number and the QR code of its scan page) the way it's printed, sends
//   the picture to a label printer (redmine_qbo_labels) and follows the print job.
// * The label list prints the checked labels in one go: it draws each one the same way and sends them one by one.
// * The label list's search hides the labels that don't match as you type. Only hiding, so labels checked in one
//   search stay checked in the next and still go on the sign or get printed; the count says how many are checked.
// * The scan page (what the QR code opens) requests the item as soon as it opens, then lets the person change how
//   many or take it back.
// * The label form fills in the part number and vendor from the QuickBooks product/service picked.
//
// JSON is asked for with an Accept header: Redmine treats .json URLs as its REST API, without the session.
(function () {
  "use strict";

  function csrfToken() {
    return $('meta[name="csrf-token"]').attr("content");
  }

  function send(method, url, data) {
    return $.ajax({ url: url, method: method, data: data, dataType: "json",
                    headers: { "X-CSRF-Token": csrfToken(), Accept: "application/json" } });
  }

  function errorText(xhr, fallback) {
    var json = xhr && xhr.responseJSON;
    return json && json.errors && json.errors.length ? json.errors.join(" ") : fallback;
  }

  // The label ---------------------------------------------------------------------------------------------------

  var FONT = 'QboLabel, "DejaVu Sans", Arial, sans-serif';
  var BLACK_BELOW = 160;
  var GAP = 18;         // between the QR code and the text
  var RIGHT = 10;       // margin at the right edge of the roll

  function fontAt(size) { return "700 " + size + "px " + FONT; }

  // The words in lines no wider than width at this size, or null when a word doesn't fit
  function wrap(ctx, text, width, size) {
    ctx.font = fontAt(size);
    var words = text.split(/\s+/).filter(Boolean), lines = [], line = "";
    for (var i = 0; i < words.length; i += 1) {
      if (ctx.measureText(words[i]).width > width) { return null; }
      var next = line ? line + " " + words[i] : words[i];
      if (ctx.measureText(next).width <= width) { line = next; } else { lines.push(line); line = words[i]; }
    }
    if (line) { lines.push(line); }
    return lines;
  }

  // The biggest size (down to min) whose lines fit in width x height, at most maxLines lines
  function fit(ctx, text, width, height, maxSize, minSize, maxLines) {
    for (var size = maxSize; size >= minSize; size -= 2) {
      var lines = wrap(ctx, text, width, size);
      if (lines && lines.length <= maxLines && lines.length * size * 1.08 <= height) {
        return { size: size, lines: lines };
      }
    }
    return { size: minSize, lines: (wrap(ctx, text, width, minSize) || [text]).slice(0, maxLines) };
  }

  // Draws the QR code as big as the label is tall, with a quiet zone, at the left
  function drawQr(ctx, text, height) {
    var qr = qrcode(0, "M");
    qr.addData(text);
    qr.make();
    var count = qr.getModuleCount();
    var cell = Math.max(1, Math.floor(height / (count + 4)));
    var size = cell * count, offset = Math.floor((height - size) / 2);
    ctx.fillStyle = "#000";
    for (var row = 0; row < count; row += 1) {
      for (var col = 0; col < count; col += 1) {
        if (qr.isDark(row, col)) { ctx.fillRect(offset + col * cell, offset + row * cell, cell, cell); }
      }
    }
    return offset + size;
  }

  function threshold(ctx, width, height) {
    var image = ctx.getImageData(0, 0, width, height), px = image.data;
    for (var i = 0; i < px.length; i += 4) {
      var gray = 0.299 * px[i] + 0.587 * px[i + 1] + 0.114 * px[i + 2];
      var value = (px[i + 3] > 0 && gray < BLACK_BELOW) ? 0 : 255;
      px[i] = px[i + 1] = px[i + 2] = value;
      px[i + 3] = 255;
    }
    ctx.putImageData(image, 0, 0);
  }

  // A label's name, part number and scan page URL from an element's data-name, data-part-number and data-url
  function labelOf(element) {
    var $e = $(element);
    return { name: $e.attr("data-name"), partNumber: $e.attr("data-part-number"), url: $e.attr("data-url") };
  }

  // The label: the QR code at left; the name (up to 3 lines, as big as fits) and the part number at right
  function drawLabel(canvas, label) {
    label = label || labelOf(canvas);
    var width = canvas.width, height = canvas.height;
    var ctx = canvas.getContext("2d");
    ctx.fillStyle = "#fff";
    ctx.fillRect(0, 0, width, height);

    var left = (window.qrcode && label.url ? drawQr(ctx, String(label.url), height) : 0) + GAP;
    var textWidth = width - left - RIGHT;
    var name = String(label.name || "").trim();
    var part = String(label.partNumber || "").trim();

    ctx.fillStyle = "#000";
    ctx.textBaseline = "alphabetic";
    var partFit = part ? fit(ctx, part, textWidth, Math.round(height * 0.3), Math.round(height * 0.26), 16, 1) : null;
    var partHeight = partFit ? Math.round(partFit.size * 1.15) : 0;
    var nameFit = fit(ctx, name, textWidth, height - partHeight - 8, Math.round(height * 0.42), 16, 3);

    var lineHeight = Math.round(nameFit.size * 1.08);
    var block = nameFit.lines.length * lineHeight + partHeight;
    var y = Math.max(0, Math.round((height - block) / 2));
    ctx.font = fontAt(nameFit.size);
    nameFit.lines.forEach(function (line) {
      y += lineHeight;
      ctx.fillText(line, left, y - Math.round(nameFit.size * 0.22));
    });
    if (partFit) {
      ctx.font = fontAt(partFit.size);
      ctx.fillText(partFit.lines[0], left, y + partHeight - Math.round(partFit.size * 0.22));
    }
    threshold(ctx, width, height);
  }

  // Runs done once the label font has loaded (or right away, when it can't be told), so labels print in it
  function whenFontLoaded(done) {
    if (!(document.fonts && document.fonts.load)) { done(); return; }
    document.fonts.load(fontAt(60), "A").then(done, done);
  }

  function initLabelPage() {
    var canvas = $("canvas.purchase-label-preview")[0];
    if (!canvas) { return; }
    drawLabel(canvas);
    // Redraw once the label font has loaded (the first draw may use a fallback font)
    whenFontLoaded(function () { drawLabel(canvas); });
  }

  var following = null;

  function follow($status, url) {
    clearTimeout(following);
    following = setTimeout(function () {
      $.ajax({ url: url, dataType: "json", headers: { Accept: "application/json" } })
        .done(function (job) {
          $status.text(job.error ? job.status_label + ": " + job.error : job.status_label)
                 .toggleClass("error", job.status === "failed" || job.status === "expired");
          if (!job.finished) { follow($status, url); }
        })
        .fail(function () { follow($status, url); });
    }, 1500);
  }

  $(document).on("submit", "form.purchase-label-print", function (event) {
    event.preventDefault();
    var $form = $(this), $status = $form.find(".purchase-label-print-status");
    var canvas = $("canvas.purchase-label-preview")[0];
    drawLabel(canvas);
    $form.find("button").prop("disabled", true);
    $status.removeClass("error").text($form.data("sending"));
    send("POST", $form.data("url"), {
      image: canvas.toDataURL("image/png"),
      printer_id: $form.find("[name=printer_id]").val(),
      copies: $form.find("[name=copies]").val()
    }).done(function (data) {
      if (!data.printer_online) { $status.text($form.data("offline")); }
      follow($status, data.url);
    }).fail(function (xhr) {
      $status.addClass("error").text(errorText(xhr, "Error"));
    }).always(function () {
      $form.find("button").prop("disabled", false);
    });
  });

  // Printing the checked labels -----------------------------------------------------------------------------------

  // Follows several print jobs at once, saying how many have printed, until they've all finished
  function followAll($status, $box, urls, offline) {
    var finished = {}, failed = 0, total = urls.length;
    function poll() {
      var pending = urls.filter(function (url) { return !finished[url]; });
      if (!pending.length) { return; }
      $.when.apply($, pending.map(function (url) {
        return $.ajax({ url: url, dataType: "json", headers: { Accept: "application/json" } }).done(function (job) {
          if (!job.finished) { return; }
          finished[url] = true;
          if (job.status === "failed" || job.status === "expired") { failed += 1; }
        });
      })).always(function () {
        var done = Object.keys(finished).length;
        var text = $box.data("printed").replace("%{done}", done - failed).replace("%{total}", total);
        if (failed) { text += " " + $box.data("failed").replace("%{count}", failed); }
        if (offline && done < total) { text += " " + $box.data("offline"); }
        $status.text(text).toggleClass("error", failed > 0);
        if (done < total) { following = setTimeout(poll, 1500); }
      });
    }
    clearTimeout(following);
    following = setTimeout(poll, 1500);
  }

  $(document).on("click", ".purchase-label-bulk-print-button", function () {
    var $box = $(this).closest(".purchase-label-bulk-print-controls"), $button = $(this);
    var $status = $box.find(".purchase-label-print-status"), canvas = $box.find("canvas")[0];
    var checked = $("table.purchase-labels input[name='ids[]']:checked").toArray();
    clearTimeout(following);
    $status.removeClass("error");
    if (!checked.length) { $status.addClass("error").text($box.data("none")); return; }

    var printerId = $box.find("[name=printer_id]").val(), copies = $box.find("[name=copies]").val();
    var urls = [], offline = false, errors = [];
    $button.prop("disabled", true);

    function sendNext(index) {
      if (index >= checked.length) {
        $button.prop("disabled", false);
        var text = $box.data("sent").replace("%{count}", urls.length);
        if (offline) { text += " " + $box.data("offline"); }
        if (errors.length) { text += " " + errors.join(" "); }
        $status.text(text).toggleClass("error", errors.length > 0);
        if (urls.length && !errors.length) { followAll($status, $box, urls, offline); }
        return;
      }
      var label = labelOf(checked[index]);
      $status.text($box.data("sending").replace("%{done}", index + 1).replace("%{total}", checked.length));
      drawLabel(canvas, label);
      send("POST", $(checked[index]).attr("data-print-url"), {
        image: canvas.toDataURL("image/png"), printer_id: printerId, copies: copies
      }).done(function (data) {
        urls.push(data.url);
        if (!data.printer_online) { offline = true; }
      }).fail(function (xhr) {
        errors.push(label.name + ": " + errorText(xhr, "Error"));
      }).always(function () { sendNext(index + 1); });
    }
    whenFontLoaded(function () { sendNext(0); });
  });

  // Searching the label list ----------------------------------------------------------------------------------------

  function initLabelSearch() {
    var $filter = $(".purchase-label-filter");
    if (!$filter.length) { return; }
    var $table = $("table.purchase-labels"), $rows = $table.find("tr.purchase-label");
    var $search = $("#purchase-label-search"), $onlyChecked = $("#purchase-label-only-checked");
    var $count = $filter.find(".purchase-label-checked-count"), $uncheck = $filter.find(".purchase-label-uncheck-all");

    // Each row's name, part number and vendor, lower case, worked out once
    $rows.each(function () {
      var $row = $(this);
      $row.data("search", [$row.find(".name").text(), $row.find(".part-number").text(), $row.find(".vendor").text()]
        .join(" ").toLowerCase());
    });

    function box($row) { return $row.find("input[name='ids[]']"); }

    // Every word typed has to be somewhere in the row (name, part number or vendor), in any order
    function apply() {
      var words = $search.val().toLowerCase().split(/\s+/).filter(Boolean), only = $onlyChecked.prop("checked");
      var shown = 0;
      $rows.each(function () {
        var $row = $(this), text = $row.data("search");
        var match = words.every(function (word) { return text.indexOf(word) >= 0; }) && (!only || box($row).prop("checked"));
        $row.prop("hidden", !match);
        if (match) { shown += 1; }
      });
      $table.find("tr.purchase-label-no-match").prop("hidden", shown > 0);
      updateChecked();
    }

    // How many are checked in all (hidden ones too), and the check all box for the rows shown
    function updateChecked() {
      var checked = $rows.find("input[name='ids[]']:checked").length;
      $count.text(checked ? $filter.data("checked").replace("%{count}", checked) : "");
      $uncheck.prop("hidden", !checked);
      var $shown = $rows.filter(":not([hidden])").find("input[name='ids[]']");
      $table.find(".purchase-request-toggle-all").prop("checked", $shown.length > 0 && !$shown.is(":not(:checked)"));
    }

    $search.on("input", apply);
    // Enter in the search box would send the sign form
    $search.on("keydown", function (event) { if (event.key === "Enter") { event.preventDefault(); } });
    $onlyChecked.on("change", apply);
    $table.on("change", "input[name='ids[]']", updateChecked);
    $uncheck.on("click", function (event) {
      event.preventDefault();
      $rows.find("input[name='ids[]']").prop("checked", false);
      apply();
    });
    apply(); // the browser may bring back a search (and checks) after Back
  }

  // The label form ----------------------------------------------------------------------------------------------

  // A QuickBooks product/service picked from the name's suggestions (redmine_qbo_lineitems): its part number is the
  // product/service's SKU, and its vendor the one it was last ordered from (or its preferred vendor), when it has one
  $(document).on("lineitem:select", ".purchase-label-form .line-item-description", function (event, item) {
    var $form = $(this).closest(".purchase-label-form");
    $form.find(".purchase-label-part-number").val(item.sku || "");
    if (item.vendor_id) { $form.find(".purchase-label-vendor").val(String(item.vendor_id)); }
  });

  // The scan page -----------------------------------------------------------------------------------------------

  function initScanPage() {
    var $scan = $(".purchase-label-scan");
    if (!$scan.length) { return; }
    var $result = $scan.find(".purchase-label-scan-result");
    var $message = $scan.find(".purchase-label-scan-message"), $details = $scan.find(".purchase-label-scan-details");
    var $controls = $scan.find(".purchase-label-scan-controls"), $again = $scan.find(".purchase-label-scan-again");
    var $qty = $scan.find(".purchase-label-scan-quantity");
    var additionUrl = null, saving = null;

    function show(message, details, state) {
      $result.prop("hidden", false).attr("data-state", state || "");
      $message.text(message);
      $details.text(details || "");
    }

    function shown(data) {
      additionUrl = data.url;
      var details = [$scan.data("total-label") + ": " + data.total, data.vendor, data.on_order].filter(Boolean);
      show(data.message, details.join(" · "), data.repeat ? "repeat" : "requested");
      $qty.val(data.quantity);
      $controls.prop("hidden", !data.pending);
      $again.prop("hidden", true);
    }

    function failed(xhr) {
      var locked = xhr && xhr.status === 422;
      show(errorText(xhr, locked ? $scan.data("locked") : $scan.data("failed")), "", "error");
      $controls.prop("hidden", true);
      $again.prop("hidden", locked);
    }

    function request() {
      show($scan.data("requesting"), "", "busy");
      $again.prop("hidden", true);
      send("POST", $scan.data("url")).done(shown).fail(failed);
    }

    function saveQuantity() {
      clearTimeout(saving);
      saving = setTimeout(function () {
        var value = parseFloat($qty.val());
        if (!(value > 0) || !additionUrl) { return; }
        send("PATCH", additionUrl, { quantity: value }).done(shown).fail(failed);
      }, 600);
    }

    $scan.on("click", ".purchase-label-scan-plus, .purchase-label-scan-minus", function () {
      var step = $(this).hasClass("purchase-label-scan-plus") ? 1 : -1;
      var value = (parseFloat($qty.val()) || 0) + step;
      if (value < 1) { return; }
      $qty.val(value);
      saveQuantity();
    });
    $qty.on("input", saveQuantity);

    $scan.on("click", ".purchase-label-scan-undo", function () {
      if (!additionUrl) { return; }
      clearTimeout(saving);
      send("DELETE", additionUrl).done(function (data) {
        additionUrl = null;
        show(data.message, "", "removed");
        $controls.prop("hidden", true);
        $again.prop("hidden", false);
      }).fail(failed);
    });

    $again.on("click", request);
    request();
  }

  $(function () {
    initLabelPage();
    initScanPage();
    initLabelSearch();
  });
})();
