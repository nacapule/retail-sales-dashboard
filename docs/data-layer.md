# Data layer design

The warehouse turns the Online Retail II workbook into a small star schema that a
Power BI model can import directly. Everything is plain SQL run by the DuckDB CLI —
`make all` stages the workbook, builds the dimensional tables, runs the QA gate, and
writes Parquet extracts.

## Source and staging

The workbook has two sheets, `Year 2009-2010` (525,461 rows) and `Year 2010-2011`
(541,910 rows). Both are read with `all_varchar` and cast explicitly in staging:
type inference would coerce `Invoice` and `StockCode` to numbers and destroy the
credit-invoice prefixes ('C…') and alphanumeric product codes ('85123A'). Invoice
timestamps arrive as Excel date serials and are converted from the workbook epoch
(1899-12-30), rounded to whole seconds.

### Cross-sheet duplication

The sheets overlap: both contain the identical 1–9 December 2010 trading days
(22,523 rows in each). A plain `SELECT DISTINCT` over the union would be wrong,
because exact duplicate lines also occur legitimately *within* a sheet (repeated
scan lines on the same invoice). Staging therefore numbers identical lines within
each sheet and keeps one copy per (line values, occurrence number) pair — for a line
appearing *a* times in one sheet and *b* times in the other, max(*a*, *b*) copies
survive. That removes exactly the 22,523 double-counted rows and nothing else,
leaving 1,044,848 staged line items. A QA check verifies per-sheet row counts
outside the overlap window are untouched.

## Line classification

Each staged line gets exactly one label; the first matching rule wins:

| Rule | Label | Lines |
| --- | --- | ---: |
| 1. Stock code in the bookkeeping blocklist | excluded: service or adjustment code | 5,712 |
| 2. Unit price ≤ 0 | excluded: no positive unit price | 5,996 |
| 3. Invoice starts with 'C' | Return | 17,975 |
| 4. Quantity > 0 | Sale | 1,015,165 |
| 5. Anything else | excluded: unclassified anomaly | 0 |

The blocklist (POST, DOT, C2, C3 — postage and carriage; M, ADJUST, ADJUST2 — manual
entries; D — discounts; S — samples; B — bad-debt adjustments; BANK CHARGES,
AMAZONFEE, CRUK — fees and commission; TEST001, TEST002 — test rows) is explicit
rather than pattern-based on purpose: codes that fail the usual five-digit product
shape, such as DCGS*, SP1002, PADS, and the GIFT_* vouchers, are real merchandise
and stay in. The ordering also absorbs the workbook's edge cases: the single credit
line with a positive quantity sits on code M, and the only negative prices sit on
code B, so rules 3–4 never see either.

Zero-price lines are mostly stock corrections and damaged/lost notes (every
negative-quantity line without a credit invoice has price 0 and no customer);
they carry no revenue, so excluding them changes nothing downstream.

Excluded lines are kept in `excluded_lines` with their reason — every source row is
accounted for, and the QA gate proves fact + excluded = staged.

## Schema

| Table | Grain / contents |
| --- | --- |
| `fact_sales` | One row per Sale or Return line (1,033,140). Signed quantity and revenue; returns are negative. Degenerate `invoice_id`; `line_type` distinguishes sales from returns. |
| `dim_date` | One row per calendar day, 2009-12-01 → 2011-12-09 (739, continuous). Year, quarter, month, ISO week, weekday columns. |
| `dim_product` | 4,746 products: stock code, most frequent description (ties broken alphabetically), merchandise vs gift-voucher type. |
| `dim_customer` | 5,875 identified customers plus a key-0 guest row; 22% of fact lines are guest checkout. |
| `dim_country` | 43 transaction countries, including the source's literal 'Unspecified'. |

Returns stay in the fact table with signed quantities rather than in a separate
fact: one relationship set in the model, and measures filter on `line_type`.

## QA gate

`make qa` recomputes fourteen invariants — source row counts (drift detection
against the published dataset sizes), dedup confinement to the overlap window, full
line accounting, key integrity and uniqueness, sale/return semantics, calendar
continuity, and date bounds — and fails the build with a non-zero exit if any check
breaks. The current accounting lives in [exports/qa_summary.md](../exports/qa_summary.md).

Headline figures after classification, as recorded in the QA summary: £19,702,711
gross sale revenue, £719,762 returned, £18,982,948 net over 739 days (each figure is
rounded to the pound independently).
