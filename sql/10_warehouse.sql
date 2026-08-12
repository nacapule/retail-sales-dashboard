-- Builds the dimensional warehouse. The operational-code blocklist is explicit because
-- similarly shaped codes such as DCGS*, SP*, PADS, and GIFT_* represent valid merchandise.

-- Each line gets exactly one label, first matching rule wins: Sale and Return
-- become fact rows, every other label is an exclusion reason.
CREATE OR REPLACE TEMP TABLE classified_lines AS
WITH labeled_lines AS (
    SELECT
        *,
        CASE
            WHEN stock_code IN (
                'ADJUST',
                'ADJUST2',
                'AMAZONFEE',
                'B',
                'BANK CHARGES',
                'C2',
                'C3',
                'CRUK',
                'D',
                'DOT',
                'M',
                'POST',
                'S',
                'TEST001',
                'TEST002'
            ) THEN 'service or adjustment code'
            WHEN unit_price <= 0 THEN 'no positive unit price'
            WHEN starts_with(invoice_id, 'C') THEN 'Return'
            WHEN quantity > 0 THEN 'Sale'
            ELSE 'unclassified anomaly'
        END AS classification
    FROM stg_lines
)
SELECT
    * EXCLUDE (classification),
    CASE
        WHEN classification IN ('Sale', 'Return') THEN classification
    END AS line_type,
    CASE
        WHEN classification NOT IN ('Sale', 'Return') THEN classification
    END AS exclude_reason
FROM labeled_lines;

CREATE OR REPLACE TABLE excluded_lines AS
SELECT
    invoice_id,
    stock_code,
    description,
    quantity,
    invoice_ts,
    unit_price,
    customer_id,
    country,
    sheet_no,
    line_seq,
    exclude_reason
FROM classified_lines
WHERE exclude_reason IS NOT NULL;

CREATE OR REPLACE TABLE dim_date AS
WITH date_spine AS (
    SELECT CAST(date_value AS DATE) AS date
    FROM generate_series(
        (SELECT min(CAST(invoice_ts AS DATE)) FROM stg_lines),
        (SELECT max(CAST(invoice_ts AS DATE)) FROM stg_lines),
        INTERVAL '1 day'
    ) AS dates(date_value)
)
SELECT
    CAST(strftime(date, '%Y%m%d') AS INTEGER) AS date_key,
    date,
    CAST(extract(YEAR FROM date) AS INTEGER) AS year,
    CAST(extract(QUARTER FROM date) AS INTEGER) AS quarter_of_year,
    'Q' || CAST(extract(QUARTER FROM date) AS VARCHAR) AS quarter_name,
    CAST(extract(MONTH FROM date) AS INTEGER) AS month_of_year,
    strftime(date, '%B') AS month_name,
    strftime(date, '%Y-%m') AS year_month,
    CAST(strftime(date, '%V') AS INTEGER) AS iso_week,
    CAST(extract(DAY FROM date) AS INTEGER) AS day_of_month,
    CAST(extract(ISODOW FROM date) AS INTEGER) AS day_of_week,
    strftime(date, '%A') AS day_name,
    extract(ISODOW FROM date) IN (6, 7) AS is_weekend
FROM date_spine;

CREATE OR REPLACE TABLE dim_product AS
WITH description_counts AS (
    SELECT
        stock_code,
        description,
        count(*) AS usage_count
    FROM classified_lines
    WHERE line_type IS NOT NULL
        AND description IS NOT NULL
    GROUP BY stock_code, description
),
preferred_descriptions AS (
    SELECT
        stock_code,
        description
    FROM description_counts
    QUALIFY row_number() OVER (
        PARTITION BY stock_code
        ORDER BY usage_count DESC, description
    ) = 1
),
products AS (
    SELECT DISTINCT stock_code
    FROM classified_lines
    WHERE line_type IS NOT NULL
)
SELECT
    CAST(row_number() OVER (ORDER BY products.stock_code) AS INTEGER) AS product_key,
    products.stock_code,
    coalesce(preferred_descriptions.description, 'Unknown item') AS description,
    CASE
        WHEN starts_with(products.stock_code, 'GIFT') THEN 'Gift voucher'
        ELSE 'Merchandise'
    END AS product_type
FROM products
LEFT JOIN preferred_descriptions USING (stock_code);

CREATE OR REPLACE TABLE dim_customer AS
SELECT
    0::INTEGER AS customer_key,
    NULL::INTEGER AS customer_id,
    FALSE AS is_identified
UNION ALL
SELECT
    CAST(row_number() OVER (ORDER BY customer_id) AS INTEGER) AS customer_key,
    customer_id,
    TRUE AS is_identified
FROM (
    SELECT DISTINCT customer_id
    FROM classified_lines
    WHERE line_type IS NOT NULL
        AND customer_id IS NOT NULL
) AS customers;

CREATE OR REPLACE TABLE dim_country AS
SELECT
    CAST(row_number() OVER (ORDER BY country) AS INTEGER) AS country_key,
    country
FROM (
    SELECT DISTINCT country
    FROM classified_lines
    WHERE line_type IS NOT NULL
) AS countries;

CREATE OR REPLACE TABLE fact_sales AS
SELECT
    row_number() OVER (
        ORDER BY
            classified_lines.invoice_ts,
            classified_lines.invoice_id,
            classified_lines.stock_code,
            classified_lines.line_seq
    ) AS sale_key,
    classified_lines.invoice_id,
    classified_lines.line_type,
    CAST(strftime(classified_lines.invoice_ts, '%Y%m%d') AS INTEGER) AS date_key,
    classified_lines.invoice_ts,
    dim_product.product_key,
    coalesce(dim_customer.customer_key, 0) AS customer_key,
    dim_country.country_key,
    classified_lines.quantity,
    classified_lines.unit_price,
    CAST(
        classified_lines.quantity * classified_lines.unit_price
        AS DECIMAL(14, 4)
    ) AS line_revenue
FROM classified_lines
INNER JOIN dim_product USING (stock_code)
LEFT JOIN dim_customer
    ON classified_lines.customer_id = dim_customer.customer_id
INNER JOIN dim_country USING (country)
WHERE classified_lines.line_type IS NOT NULL;
