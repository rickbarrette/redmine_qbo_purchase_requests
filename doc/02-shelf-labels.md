# Shelf labels

A shelf label goes where something is kept: on the shelf, the bin or the case. It has the thing's name, its part number and a QR code. When it's running low, scan the code with your phone's camera and it's requested. There's nothing to type.

Shelf labels don't count anything. They're a shortcut for asking, not inventory.

## Requesting with your phone

1. Open your phone's camera and point it at the label's QR code.
2. Tap the link that comes up. If your phone isn't logged in to Redmine, log in first; it carries on afterwards.
3. The page says **Requested**, with the total everyone has asked for so far.

That's it. While it hasn't been ordered yet, the page also lets you:

* change how many with **−** and **+**;
* take it back with **Undo** if you scanned it by mistake.

Scanning the same label again within a few minutes doesn't ask twice: the page shows your earlier request instead. If some of it is already on order, the page says so.

Each scan asks for the label's quantity, e.g. one case. It's added to the open request for the same thing, just like asking from **Request items**.

## Making a label

1. **Purchase requests** » **Shelf labels** » **New shelf label**.
2. Start typing the name and pick the QuickBooks product/service from the suggestions. That fills in the part number and the vendor. You can also type anything that isn't in QuickBooks.
3. Set **Quantity per scan**: how many one scan asks for.
4. Click **Create**. The label's page shows the label as it will print. Making several? **Create and add another** saves it and opens a blank form with the same vendor; print them afterwards from the list, or put them on a sign.
5. Pick how many copies and click **Print label**. The page says when it's printed.

## Importing labels from a spreadsheet

For lots of labels at once, e.g. supplies that aren't in QuickBooks, import them from a spreadsheet.

1. **Purchase requests** » **Shelf labels** » **Import CSV**. **Download an example file** shows the layout.
2. Make a spreadsheet with a header row and one label a row: **Name** (required), **Part number**, **Vendor** and **Quantity** (how many one scan asks for; 1 when blank). The vendor has to be spelled the way it is in QuickBooks.
3. Save it as CSV (in Excel: *Save As* » *CSV*; in Google Sheets: *File* » *Download* » *CSV*), then choose the file, or copy the rows and paste them in.
4. Click **Preview**. Nothing is saved yet: the preview shows what each row will do. **New** rows are imported. **Skipped** rows are already labels. **Error** rows say what's wrong; fix them in the spreadsheet and import it again.
5. Click **Import**. The new labels come back checked on the list, ready to print one by one or put on a sign.

Importing the same file again only adds the rows that are new.

## Making a sign

A sign puts several items on one sheet of paper, e.g. for a cabinet door or the wall above a bench. Each item gets its QR code, name and part number, and scanning one works just like scanning a shelf label.

1. **Purchase requests** » **Shelf labels**.
2. Check the labels to put on the sign. Every item on a sign needs a shelf label first.
3. Below the list, give it a title (e.g. *Paint booth*), pick how many across and the paper. 2 across gives big codes that scan from a step away; 8 or 10 across fit the most on a page, with small codes and small type, for scanning up close.
4. Click **Make a sign (PDF)**. The PDF opens in a new tab: print it on the office printer.

Changing a label's name or part number means printing it again, but the QR code stays the same, so old copies still work. Deleting a label stops its printed copies from working.
