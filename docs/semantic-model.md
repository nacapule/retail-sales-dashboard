# Semantic model

The Power BI model lives in `pbip/` as a PBIP project with the model serialized as
TMDL text, so every table, relationship, and measure is reviewable in version control.
Power BI Desktop opens `pbip/retail-sales-dashboard.pbip`; the `ProjectFolder`
parameter (default `C:\Users\alejandro\retail-sales-dashboard`) points the import
queries at the repo's `exports/parquet/` and `data/reference/` outputs, so the model
refreshes entirely from local files.

## Tables

The five warehouse tables import from Parquet with their SQL names and grain
unchanged: `fact_sales` (1,033,140 sale and return lines) plus the date, product,
customer, and country dimensions. Three small `ref_*` tables import the published
result CSVs from the companion replenishment project for the fulfillment page.
Relationships are the four many-to-one star joins on the surrogate keys, single
direction. `dim_date` is marked as the model's date table; month, day, and quarter
names sort by their numeric columns. Key columns and raw fact numerics are hidden —
all reporting goes through explicit measures.

## Measures

Twenty-four measures — twenty-one on `fact_sales` plus three `SELECTEDVALUE`
helpers on `ref_policy_comparison` — organized in display folders:

- **Sales** — Gross Sales, Returns Value, Net Revenue, Return Rate %, Units Sold,
  Units Returned, Net Units. Returns are stored signed in the fact, so gross/net
  splits are `line_type` filters, never separate tables.
- **Orders** — Orders (distinct sale invoices), Average Order Value, Items per
  Order, Average Selling Price, Products Sold.
- **Customers** — Active Customers, Revenue per Customer (identified customers
  only), Guest Revenue Share (22% of lines carry no customer id; they are a key-0
  guest member, never dropped).
- **Time intelligence** — PY, YoY %, YTD, and rolling-28-day variants built on the
  marked date table.
- **Replenishment** — selection helpers over the reference policy table.

## RFM segmentation

`dim_customer` carries calculated columns scoring each identified customer as of the
dataset's final sale date: recency in days, frequency as distinct sale invoices, and
net monetary value. Each dimension becomes a 1–5 quintile score (RANKX over the
scored population; ties share a rank so tied customers always land in the same
quintile). Recency ranks descending so 5 always means best. An 8-segment grid over
the recency score and the rounded frequency+monetary average labels customers from
"Champions" to "Lost"; guests and customers with no sale lines are "Not scored".

## Editing workflow

The TMDL files are the source of truth. After editing them, close and reopen the
project in Power BI Desktop — it reads the definition only at open time, and Refresh
re-runs the in-memory queries, not the files on disk.
