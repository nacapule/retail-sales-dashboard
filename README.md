# Retail Sales Dashboard

An interactive Power BI report over two years of UCI Online Retail II transactions,
built on a small DuckDB star schema. This is the presentation layer for the same
retailer's data used in
[inventory-replenishment-optimization](https://github.com/nacapule/inventory-replenishment-optimization):
that project decides weekly order quantities; this one covers the full path from raw
workbook to report page — typed staging, dimensional warehouse, semantic model, and
report, all reviewable as text. The Power BI project is stored in PBIP/TMDL and PBIR
formats, so tables, relationships, measures, and every visual live in version control
as code.

## Report

**Sales overview** — revenue, orders, order value, and return rate over 25 months of
trading, by market and by product.

![Sales overview](docs/img/sales-overview.png)

**Customers** — RFM segmentation computed in DAX (quintile scores over recency,
frequency, and monetary value; eight-segment grid), guest-checkout share, and active
customers over time.

![Customers](docs/img/customers.png)

**Orders & products** — order economics for a wholesale-heavy retailer (284 items per
average order at a £1.76 average selling price), weekday pattern, and the full
product field as units × revenue.

![Orders & products](docs/img/orders-products.png)

**Fulfillment** — the companion replenishment project's published results as report
material: fill rate and modeled cost per allocation policy, per-SKU order decisions,
and the forecast backtest behind them.

![Fulfillment](docs/img/fulfillment.png)

## Data layer

- 1,067,371 source rows across the workbook's two sheets. The sheets duplicate the
  1–9 December 2010 trading days; staging removes the double-count with a rule that
  still preserves legitimate repeated scan lines within a sheet.
- Line items are classified once, with every row accounted for: product sales, returns
  (credit invoices), and excluded bookkeeping lines (postage, manual adjustments, fees,
  test rows), each with a stated reason.
- Star schema: `fact_sales` (1,033,140 sale and return lines, signed quantities) with
  `dim_date`, `dim_product`, `dim_customer`, and `dim_country`.
- A QA gate fails the build on any broken invariant — source row-count drift, lost
  lines, orphan keys, or classification anomalies. The current accounting is in
  [exports/qa_summary.md](exports/qa_summary.md).

Design notes: [docs/data-layer.md](docs/data-layer.md) ·
[docs/semantic-model.md](docs/semantic-model.md)

## Build

```bash
make data   # download the UCI workbook (43.5 MB)
make all    # stage, model, QA, and export Parquet extracts
```

Requires GNU make and the [DuckDB CLI](https://duckdb.org/docs/installation/); the
build loads DuckDB's `excel` extension on first run. Outputs land in
`warehouse/retail.duckdb` and `exports/parquet/`, which the Power BI model imports —
open `pbip/retail-sales-dashboard.pbip` in Power BI Desktop and set the
`ProjectFolder` parameter to the repo root.

## Data citation

Daqing Chen (2012), *Online Retail II*, UCI Machine Learning Repository.
[DOI 10.24432/C5CG6D](https://doi.org/10.24432/C5CG6D). CC BY 4.0.
