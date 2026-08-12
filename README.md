# Retail Sales Dashboard

An interactive Power BI report over two years of UCI Online Retail II transactions,
built on a small DuckDB star schema. This is the presentation layer for the same
retailer's data used in
[inventory-replenishment-optimization](https://github.com/nacapule/inventory-replenishment-optimization):
that project decides weekly order quantities; this one covers the full path from raw
workbook to report page — typed staging, dimensional warehouse, semantic model, and
report, all reviewable as text.

Work in progress. The data layer and the semantic model are complete: the Power BI
project is stored in PBIP/TMDL format ([pbip/](pbip/), documented in
[docs/semantic-model.md](docs/semantic-model.md)), so tables, relationships, and all
measures live in version control as reviewable text. Report pages are next.

## Data layer

- 1,067,371 source rows across the workbook's two sheets. The sheets duplicate the
  1–9 December 2010 trading days; staging removes the double-count with a rule that
  still preserves legitimate repeated scan lines within a sheet.
- Line items are classified once, with every row accounted for: product sales, returns
  (credit invoices), and excluded bookkeeping lines (postage, manual adjustments, fees,
  test rows), each with a stated reason.
- Star schema: `fact_sales` (sale and return lines, signed quantities) with `dim_date`,
  `dim_product`, `dim_customer`, and `dim_country`.
- A QA gate fails the build on any broken invariant — source row-count drift, lost
  lines, orphan keys, or classification anomalies. The current accounting is in
  [exports/qa_summary.md](exports/qa_summary.md).

## Build

```bash
make data   # download the UCI workbook (43.5 MB)
make all    # stage, model, QA, and export Parquet extracts
```

Requires GNU make and the [DuckDB CLI](https://duckdb.org/docs/installation/); the
build loads DuckDB's `excel` extension on first run. Outputs land in
`warehouse/retail.duckdb` and `exports/parquet/`, which the Power BI model imports.

## Data citation

Daqing Chen (2012), *Online Retail II*, UCI Machine Learning Repository.
[DOI 10.24432/C5CG6D](https://doi.org/10.24432/C5CG6D). CC BY 4.0.
