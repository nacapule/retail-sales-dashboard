-- Reconciles the source, staging, and dimensional layers, writes the Markdown QA
-- summary, and raises a terminal error if any invariant fails.

CREATE OR REPLACE TABLE qa_checks (
    check_name VARCHAR,
    passed BOOLEAN,
    detail VARCHAR
);

INSERT INTO qa_checks
WITH source_counts AS (
    SELECT
        count(*) FILTER (WHERE sheet_no = 1) AS sheet_1_rows,
        count(*) FILTER (WHERE sheet_no = 2) AS sheet_2_rows
    FROM stg_raw
)
SELECT
    'source sheet row counts',
    sheet_1_rows = 525461 AND sheet_2_rows = 541910,
    format(
        'sheet 1: {:,}; sheet 2: {:,}',
        sheet_1_rows,
        sheet_2_rows
    )
FROM source_counts;

INSERT INTO qa_checks
SELECT
    'staged line count',
    count(*) = 1044848,
    format('{:,} rows; expected 1,044,848', count(*))
FROM stg_lines;

INSERT INTO qa_checks
WITH raw_outside AS (
    SELECT
        count(*) FILTER (
            WHERE sheet_no = 1
                AND CAST(
                    TIMESTAMP '1899-12-30'
                        + to_seconds(
                            CAST(
                                round(CAST(InvoiceDate AS DOUBLE) * 86400)
                                AS BIGINT
                            )
                        )
                    AS DATE
                ) NOT BETWEEN DATE '2010-12-01' AND DATE '2010-12-09'
        ) AS sheet_1_rows,
        count(*) FILTER (
            WHERE sheet_no = 2
                AND CAST(
                    TIMESTAMP '1899-12-30'
                        + to_seconds(
                            CAST(
                                round(CAST(InvoiceDate AS DOUBLE) * 86400)
                                AS BIGINT
                            )
                        )
                    AS DATE
                ) NOT BETWEEN DATE '2010-12-01' AND DATE '2010-12-09'
        ) AS sheet_2_rows
    FROM stg_raw
),
staged_outside AS (
    SELECT
        count(*) FILTER (
            WHERE sheet_no = 1
                AND CAST(invoice_ts AS DATE)
                    NOT BETWEEN DATE '2010-12-01' AND DATE '2010-12-09'
        ) AS sheet_1_rows,
        count(*) FILTER (
            WHERE sheet_no = 2
                AND CAST(invoice_ts AS DATE)
                    NOT BETWEEN DATE '2010-12-01' AND DATE '2010-12-09'
        ) AS sheet_2_rows
    FROM stg_lines
)
SELECT
    'deduplication confined to overlap window',
    raw_outside.sheet_1_rows = staged_outside.sheet_1_rows
        AND raw_outside.sheet_2_rows = staged_outside.sheet_2_rows,
    format(
        'outside-window rows, raw/staged: sheet 1 {:,}/{:,}; sheet 2 {:,}/{:,}',
        raw_outside.sheet_1_rows,
        staged_outside.sheet_1_rows,
        raw_outside.sheet_2_rows,
        staged_outside.sheet_2_rows
    )
FROM raw_outside
CROSS JOIN staged_outside;

INSERT INTO qa_checks
WITH row_counts AS (
    SELECT
        (SELECT count(*) FROM fact_sales) AS fact_rows,
        (SELECT count(*) FROM excluded_lines) AS excluded_rows,
        (SELECT count(*) FROM stg_lines) AS staged_rows
)
SELECT
    'full line accounting',
    fact_rows + excluded_rows = staged_rows,
    format(
        'fact {:,} + excluded {:,} = staged {:,}',
        fact_rows,
        excluded_rows,
        staged_rows
    )
FROM row_counts;

INSERT INTO qa_checks
SELECT
    'no unclassified anomalies',
    count(*) = 0,
    format('{:,} rows', count(*))
FROM excluded_lines
WHERE exclude_reason = 'unclassified anomaly';

INSERT INTO qa_checks
SELECT
    'fact keys are non-null',
    count(*) = 0,
    format('{:,} rows with a null key', count(*))
FROM fact_sales
WHERE sale_key IS NULL
    OR date_key IS NULL
    OR product_key IS NULL
    OR customer_key IS NULL
    OR country_key IS NULL;

INSERT INTO qa_checks
WITH orphan_counts AS (
    SELECT
        (
            SELECT count(*)
            FROM fact_sales
            ANTI JOIN dim_date USING (date_key)
        ) AS date_orphans,
        (
            SELECT count(*)
            FROM fact_sales
            ANTI JOIN dim_product USING (product_key)
        ) AS product_orphans,
        (
            SELECT count(*)
            FROM fact_sales
            ANTI JOIN dim_customer USING (customer_key)
        ) AS customer_orphans,
        (
            SELECT count(*)
            FROM fact_sales
            ANTI JOIN dim_country USING (country_key)
        ) AS country_orphans
)
SELECT
    'fact foreign keys resolve',
    date_orphans = 0
        AND product_orphans = 0
        AND customer_orphans = 0
        AND country_orphans = 0,
    format(
        'orphans, date/product/customer/country: {:,}/{:,}/{:,}/{:,}',
        date_orphans,
        product_orphans,
        customer_orphans,
        country_orphans
    )
FROM orphan_counts;

INSERT INTO qa_checks
SELECT
    'sale line semantics',
    count(*) = 0,
    format('{:,} invalid Sale rows', count(*))
FROM fact_sales
WHERE line_type = 'Sale'
    AND (
        quantity > 0
        AND unit_price > 0
        AND NOT starts_with(invoice_id, 'C')
    ) IS NOT TRUE;

INSERT INTO qa_checks
SELECT
    'return line semantics',
    count(*) = 0,
    format('{:,} invalid Return rows', count(*))
FROM fact_sales
WHERE line_type = 'Return'
    AND (
        quantity < 0
        AND unit_price > 0
        AND starts_with(invoice_id, 'C')
    ) IS NOT TRUE;

INSERT INTO qa_checks
WITH key_counts AS (
    SELECT
        (SELECT count(*) FROM dim_date) AS date_rows,
        (SELECT count(DISTINCT date_key) FROM dim_date) AS date_keys,
        (SELECT count(*) FROM dim_product) AS product_rows,
        (SELECT count(DISTINCT product_key) FROM dim_product) AS product_keys,
        (SELECT count(*) FROM dim_customer) AS customer_rows,
        (SELECT count(DISTINCT customer_key) FROM dim_customer) AS customer_keys,
        (SELECT count(*) FROM dim_country) AS country_rows,
        (SELECT count(DISTINCT country_key) FROM dim_country) AS country_keys
)
SELECT
    'dimension keys are unique',
    date_rows = date_keys
        AND product_rows = product_keys
        AND customer_rows = customer_keys
        AND country_rows = country_keys,
    format(
        'rows/distinct keys, date {}/{}, product {}/{}, customer {}/{}, country {}/{}',
        date_rows,
        date_keys,
        product_rows,
        product_keys,
        customer_rows,
        customer_keys,
        country_rows,
        country_keys
    )
FROM key_counts;

INSERT INTO qa_checks
SELECT
    'date dimension is continuous',
    count(*) = date_diff('day', min(date), max(date)) + 1,
    format(
        '{:,} rows from {} through {}',
        count(*),
        strftime(min(date), '%Y-%m-%d'),
        strftime(max(date), '%Y-%m-%d')
    )
FROM dim_date;

INSERT INTO qa_checks
SELECT
    'fact dates within source bounds',
    count(*) FILTER (
        WHERE CAST(invoice_ts AS DATE)
            NOT BETWEEN DATE '2009-12-01' AND DATE '2011-12-09'
    ) = 0,
    format(
        '{} through {}; {:,} out-of-bounds rows',
        strftime(min(CAST(invoice_ts AS DATE)), '%Y-%m-%d'),
        strftime(max(CAST(invoice_ts AS DATE)), '%Y-%m-%d'),
        count(*) FILTER (
            WHERE CAST(invoice_ts AS DATE)
                NOT BETWEEN DATE '2009-12-01' AND DATE '2011-12-09'
        )
    )
FROM fact_sales;

INSERT INTO qa_checks
SELECT
    'source quantities are integral',
    count(*) = 0,
    format('{:,} values would be truncated', count(*))
FROM stg_raw
WHERE CAST(CAST(CAST(Quantity AS DOUBLE) AS INTEGER) AS DOUBLE)
    IS DISTINCT FROM CAST(Quantity AS DOUBLE);

INSERT INTO qa_checks
SELECT
    'fact sale keys are unique',
    count(*) = count(DISTINCT sale_key),
    format('{:,} rows and {:,} distinct keys', count(*), count(DISTINCT sale_key))
FROM fact_sales;

.headers on
.mode markdown
.output exports/qa_summary.md
WITH metrics AS (
    SELECT
        1 AS sort_order,
        'Source rows — Year 2009-2010' AS metric,
        format('{:,}', count(*)) AS value
    FROM stg_raw
    WHERE sheet_no = 1

    UNION ALL

    SELECT
        2,
        'Source rows — Year 2010-2011',
        format('{:,}', count(*))
    FROM stg_raw
    WHERE sheet_no = 2

    UNION ALL

    SELECT
        3,
        'Duplicated December window rows removed',
        format(
            '{:,}',
            (SELECT count(*) FROM stg_raw) - (SELECT count(*) FROM stg_lines)
        )

    UNION ALL

    SELECT
        4,
        'Staged line items',
        format('{:,}', count(*))
    FROM stg_lines

    UNION ALL

    SELECT
        5,
        'Sale lines',
        format('{:,}', count(*))
    FROM fact_sales
    WHERE line_type = 'Sale'

    UNION ALL

    SELECT
        6,
        'Return lines',
        format('{:,}', count(*))
    FROM fact_sales
    WHERE line_type = 'Return'

    UNION ALL

    SELECT
        7,
        'Excluded — service or adjustment code',
        format('{:,}', count(*))
    FROM excluded_lines
    WHERE exclude_reason = 'service or adjustment code'

    UNION ALL

    SELECT
        8,
        'Excluded — no positive unit price',
        format('{:,}', count(*))
    FROM excluded_lines
    WHERE exclude_reason = 'no positive unit price'

    UNION ALL

    SELECT
        9,
        'Excluded — unclassified anomaly',
        format('{:,}', count(*))
    FROM excluded_lines
    WHERE exclude_reason = 'unclassified anomaly'

    UNION ALL

    SELECT
        10,
        'Distinct products',
        format('{:,}', count(*))
    FROM dim_product

    UNION ALL

    SELECT
        11,
        'Identified customers',
        format('{:,}', count(*))
    FROM dim_customer
    WHERE is_identified

    UNION ALL

    SELECT
        12,
        'Share of fact lines without a customer',
        format(
            '{:.2f}%',
            100.0 * count(*) FILTER (WHERE customer_key = 0) / count(*)
        )
    FROM fact_sales

    UNION ALL

    SELECT
        13,
        'Countries',
        format('{:,}', count(*))
    FROM dim_country

    UNION ALL

    SELECT
        14,
        'Date span',
        format(
            '{} to {}',
            strftime(min(date), '%Y-%m-%d'),
            strftime(max(date), '%Y-%m-%d')
        )
    FROM dim_date

    UNION ALL

    SELECT
        15,
        'Gross Sale revenue',
        format('£{:,.0f}', sum(line_revenue))
    FROM fact_sales
    WHERE line_type = 'Sale'

    UNION ALL

    SELECT
        16,
        'Return value',
        CASE
            WHEN sum(line_revenue) < 0
                THEN format('-£{:,.0f}', abs(sum(line_revenue)))
            ELSE format('£{:,.0f}', sum(line_revenue))
        END
    FROM fact_sales
    WHERE line_type = 'Return'

    UNION ALL

    SELECT
        17,
        'Net revenue',
        format('£{:,.0f}', sum(line_revenue))
    FROM fact_sales
)
SELECT
    metric AS Metric,
    value AS Value
FROM metrics
ORDER BY sort_order;
.output
.mode duckbox

SELECT
    check_name,
    passed,
    detail
FROM qa_checks
ORDER BY check_name;

SELECT
    CASE
        WHEN coalesce(bool_and(passed), FALSE) THEN 'QA passed'
        ELSE error(
            'QA failed: '
            || coalesce(
                string_agg(check_name, ', ' ORDER BY check_name)
                    FILTER (WHERE NOT passed),
                'unknown check state'
            )
        )
    END AS qa_status
FROM qa_checks;
