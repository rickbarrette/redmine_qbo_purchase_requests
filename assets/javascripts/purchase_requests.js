// The request form is redmine_qbo_lineitems' line item rows (its scripts add and remove rows and suggest as you type).
// This fills in the fields it doesn't know about from the picked suggestion.
$(document).on("lineitem:select", ".purchase-request-row .line-item-description", function (event, item) {
  var row = $(this).closest(".purchase-request-row");
  // An open request: the quantity is added to it
  row.find(".request-id-field").val(item.request_id || "");
  if (item.vendor_id) {
    row.find(".vendor-field").val(String(item.vendor_id));
  }
});

// Typing over a picked open request makes it a new request again
$(document).on("input", ".purchase-request-row .line-item-description", function () {
  $(this).closest(".purchase-request-row").find(".request-id-field").val("");
});

// The list's check all box: only the rows shown (the shelf label search hides the others)
$(document).on("change", ".purchase-request-toggle-all", function () {
  $(this).closest("table").find("tbody tr:not([hidden]) input[name='ids[]']").prop("checked", this.checked).trigger("change");
});

// Pressing Submit doesn't take the focus from the last row: leaving it adds a row (redmine_qbo_lineitems), which
// would push the button down mid-click
$(document).on("mousedown", "#purchase-request-form input[type=submit]", function (event) {
  event.preventDefault();
});
