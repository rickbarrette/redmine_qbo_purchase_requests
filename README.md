# Redmine QBO Purchase Requests

One shop-wide list of things to buy. Techs request the parts and supplies the shop keeps on hand. Whoever does the ordering works through the list grouped by QuickBooks vendor and marks things ordered and received.

This isn't inventory management, and it isn't for parts bought for a particular job: those go on the job as line items ([redmine_qbo_lineitems](https://github.com/rickbarrette/redmine_qbo_lineitems)).

## Staff guide

A how-to guide for shop staff is in [doc/](doc/). With a redmine_qbo newer than 2026.12.0, redmine_qbo's `{{qbo_doc_index}}` wiki macro lists its pages with redmine_qbo's own, and each opens in the project's wiki.

## Requirements

* **Redmine:** 7.0+
* **[redmine_qbo](https://github.com/rickbarrette/redmine_qbo)** 2026.11.2+, connected to QuickBooks: products/services and vendors come from QuickBooks
* **[redmine_qbo_lineitems](https://github.com/rickbarrette/redmine_qbo_lineitems)** 2026.12.0+: the request form is its line item rows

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
