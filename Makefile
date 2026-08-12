DUCKDB ?= duckdb
DATABASE := warehouse/retail.duckdb
DATA_URL := https://archive.ics.uci.edu/static/public/502/online%2Bretail%2Bii.zip

.PHONY: data build qa exports all clean

data:
	mkdir -p data/raw
	curl --fail --location "$(DATA_URL)" --output data/raw/online_retail_II.zip
	unzip -o data/raw/online_retail_II.zip -d data/raw
	rm -f data/raw/online_retail_II.zip

build:
	mkdir -p warehouse
	rm -f "$(DATABASE)"
	$(DUCKDB) "$(DATABASE)" -bail \
		-cmd ".read sql/00_staging.sql" \
		-cmd ".read sql/10_warehouse.sql"

qa:
	mkdir -p exports
	$(DUCKDB) "$(DATABASE)" -bail -cmd ".read sql/20_qa.sql"

exports:
	mkdir -p exports/parquet
	$(DUCKDB) "$(DATABASE)" -bail -cmd ".read sql/30_export.sql"

all:
	$(MAKE) build
	$(MAKE) qa
	$(MAKE) exports

clean:
	rm -f "$(DATABASE)"
	rm -rf exports/parquet
