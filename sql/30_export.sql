-- Produces stable Parquet extracts for the Power BI model.

COPY dim_date TO 'exports/parquet/dim_date.parquet' (FORMAT parquet);
COPY dim_product TO 'exports/parquet/dim_product.parquet' (FORMAT parquet);
COPY dim_customer TO 'exports/parquet/dim_customer.parquet' (FORMAT parquet);
COPY dim_country TO 'exports/parquet/dim_country.parquet' (FORMAT parquet);
COPY fact_sales TO 'exports/parquet/fact_sales.parquet' (FORMAT parquet);
COPY excluded_lines TO 'exports/parquet/excluded_lines.parquet' (FORMAT parquet);
