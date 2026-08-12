-- Loads both workbook sheets and removes only cross-sheet overlap; Excel serial dates
-- are converted from the workbook epoch, and within-sheet duplicate multiplicity is retained.

INSTALL excel;
LOAD excel;

CREATE OR REPLACE TABLE stg_raw AS
SELECT
    *,
    1::INTEGER AS sheet_no
FROM read_xlsx(
    'data/raw/online_retail_II.xlsx',
    sheet = 'Year 2009-2010',
    all_varchar = TRUE
)
UNION ALL BY NAME
SELECT
    *,
    2::INTEGER AS sheet_no
FROM read_xlsx(
    'data/raw/online_retail_II.xlsx',
    sheet = 'Year 2010-2011',
    all_varchar = TRUE
);

CREATE OR REPLACE TABLE stg_lines AS
WITH typed_lines AS (
    SELECT
        trim(Invoice) AS invoice_id,
        upper(trim(StockCode)) AS stock_code,
        nullif(trim(Description), '') AS description,
        CAST(CAST(Quantity AS DOUBLE) AS INTEGER) AS quantity,
        TIMESTAMP '1899-12-30'
            + to_seconds(
                CAST(round(CAST(InvoiceDate AS DOUBLE) * 86400) AS BIGINT)
            ) AS invoice_ts,
        CAST(Price AS DECIMAL(12, 4)) AS unit_price,
        CAST(CAST(nullif(trim("Customer ID"), '') AS DOUBLE) AS INTEGER) AS customer_id,
        trim(Country) AS country,
        sheet_no
    FROM stg_raw
),
sequenced_lines AS (
    SELECT
        *,
        row_number() OVER (
            PARTITION BY
                sheet_no,
                invoice_id,
                stock_code,
                description,
                quantity,
                invoice_ts,
                unit_price,
                customer_id,
                country
        ) AS line_seq
    FROM typed_lines
)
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
    line_seq
FROM sequenced_lines
QUALIFY row_number() OVER (
    PARTITION BY
        invoice_id,
        stock_code,
        description,
        quantity,
        invoice_ts,
        unit_price,
        customer_id,
        country,
        line_seq
    ORDER BY sheet_no
) = 1;
