# Redmine QBO Purchase Requests

One shop-wide list of things to buy. Techs request the parts and supplies the shop keeps on hand. Whoever does the ordering works through the list grouped by QuickBooks vendor and marks things ordered and received.

This isn't inventory management, and it isn't for parts bought for a particular job: those go on the job as line items ([redmine_qbo_lineitems](https://github.com/rickbarrette/redmine_qbo_lineitems)).

## Staff guide

A how-to guide for shop staff is in [doc/](doc/). redmine_qbo's `{{qbo_doc_index}}` wiki macro lists its pages with redmine_qbo's own, and each opens in the project's wiki.

## Requirements

* **Redmine:** 7.0+
* **[redmine_qbo](https://github.com/rickbarrette/redmine_qbo)** 2026.11.2+, connected to QuickBooks: products/services and vendors come from QuickBooks
* **[redmine_qbo_lineitems](https://github.com/rickbarrette/redmine_qbo_lineitems)** 2026.12.0+: the request form is its line item rows
* Optional: **[redmine_qbo_labels](https://github.com/rickbarrette/redmine_qbo_labels)** 2026.12.1+ and its print agent 2026.12.0+, to print shelf labels on a Brother QL label printer

## Installation

1. Copy the plugin into `plugins/redmine_qbo_purchase_requests`
2. Run `bundle exec rake redmine:plugins:migrate RAILS_ENV=production`
3. Restart Redmine
4. Run a QuickBooks sync (redmine_qbo's settings page) to load the vendors. After that, vendor changes in QuickBooks come in with redmine_qbo's syncs and webhooks.
5. Give roles the permissions below

## Requesting

**Purchase requests** (top menu) » **Request items**. Each row is one thing to buy: a description, how many and, if you know it, the vendor. Another row appears when you fill in the last one.

As you type, suggestions come up:

* **Open requests first.** One that hasn't been ordered yet says *Already requested: 3*. Pick it and your quantity is added to that request instead of starting another one. One that's already ordered says *On order*, so you can see it's coming.
* **QuickBooks products/services** after that.

Even when nobody picks the suggestion, a request for the same product/service, or with the same description (ignoring capitals and punctuation), adds to the open request. Each request keeps who asked for how many.

A new request's vendor is the one it was last ordered from, or the product/service's preferred vendor in QuickBooks.

## Ordering

The **To order** tab groups the open requests by vendor. For each vendor, check what you're ordering (everything is checked to start), pick where you ordered from and click **Mark ordered**. That records you as *ordered by* and the vendor as *ordered from*. The **On order** tab groups what's been ordered by where it was ordered from, with **Mark received**. **History** has the received, denied and cancelled requests.

A request's page shows its details and who asked for it. From there it can be edited (description and vendor), ordered, received or denied. Whoever requested something can cancel it until it's ordered, as long as nobody else has added to it.

## Shelf labels

Stick a label where something is kept: its name, part number and a QR code. When it's running low, a tech scans the code with their phone's camera, and it's requested: no typing.

```
┌───────────────────────────────┐
│ ▓▓▓▓▓▓  Brake parts           │
│ ▓▓▓▓▓▓  cleaner               │
│ ▓▓▓▓▓▓  BC-14                 │
└───────────────────────────────┘   62mm (2.4in) x 1in
```

* **Purchase requests » Shelf labels » New shelf label**: a name, a part number, a vendor and how many each scan asks for (e.g. 12 for a case). The name suggests QuickBooks products/services; picking one fills in its part number (SKU) and vendor. Anything else can be typed: a label doesn't need a product/service. It isn't inventory: nothing is counted.
* **Print label** on the label's page prints it on a label printer through [redmine_qbo_labels](https://github.com/rickbarrette/redmine_qbo_labels) (2026.12.1 or later, with print agent 2026.12.0 or later), across the 62mm roll, 1in tall (see Settings). The page shows the label as it prints. **Print checked labels** on the Shelf labels list prints every checked label in one go (a print job each, with copies of each), e.g. after an import.
* **Scanning** opens the label's page in Redmine (`/pr/<id>`; a login first if the phone isn't logged in). The page requests it as soon as it opens: the label's quantity, from its vendor, added to the open request for it like any other request. It then shows **Requested** with the total, **−**/**+** to change how many and **Undo**, while the request hasn't been ordered. Scanning again within 15 minutes doesn't request it again. If it's already on order, the page says so.
* The QR code holds Redmine's host name (Administration » Settings » General), so labels printed inside the shop work on a phone anywhere Redmine can be reached. Turn on Redmine's *Autologin* (Administration » Settings » Authentication) so techs stay logged in on their phones.
* **Importing**: **Import CSV** on the Shelf labels list makes labels from a CSV file (or pasted text), e.g. for things that aren't in QuickBooks. One label a row under a header row: **Name** (required), **Part number**, **Vendor** (a QuickBooks vendor's name) and **Quantity** (per scan, 1 when blank). Headers are matched loosely (Part #, SKU, Qty, ...), commas, semicolons or tabs work, and so do files saved by Excel. A preview shows what each row will do before anything is saved: rows with errors and rows already on the list (same name and part number) are skipped, so a file can be imported again. A part number that's a product/service's SKU links the label to it. Up to 500 rows a file; the new labels come back checked, ready for a sign.
* **Signs**: check labels on the Shelf labels list and click **Make a sign (PDF)** for one sheet with each one's QR code, name and part number, e.g. for a cabinet door or the wall above a bench. Give it a title and the paper (Letter or A4). Each item gets a box the size of a shelf label (2.4in wide, as tall as **Label height** in the settings) laid out like one: the QR code on the left, the name and part number beside it. With 1in labels a page holds 24 (3 across, 8 down); more go onto more pages. Scanning a code on the sign works just like scanning the label. The codes are drawn as shapes, so they print sharp on any printer.
* Changing a label's name or part number needs it printed again; its QR code stays the same. Deleting a label stops its printed labels from working (its requests stay).

## Settings

**Administration » Plugins » Redmine QBO Purchase Requests plugin » Configure**:

* **Require approval**: see Approval.
* **Shelf label height**: inches, 0.75 to 2 (default 1), counting the blank feed the printer adds at each end.

## Approval

Off by default. Turn on **Require approval** in the plugin's settings and new requests wait under **Awaiting approval** until someone with *Approve purchase requests* approves them. Then they show up to order.

## Permissions

All global (Administration » Roles and permissions):

| Permission | Allows |
| --- | --- |
| View purchase requests | The list and request pages |
| Add purchase requests | Requesting items, and cancelling your own requests before they're ordered |
| Order and receive purchase requests | Marking requests ordered and received, editing, denying and cancelling them |
| Approve purchase requests | Approving and denying requests, when approval is required |
| Manage shelf labels | Adding, editing, deleting and printing shelf labels. Scanning one needs *Add purchase requests* |

## License

> The MIT License (MIT)
>
> Copyright (c) 2026 Rick Barrette
>
> Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
