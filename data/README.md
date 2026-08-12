# Data

The warehouse is built from **Online Retail II** (UCI Machine Learning Repository):

- Daqing Chen (2012), Online Retail II
- DOI: https://doi.org/10.24432/C5CG6D
- Source: https://archive.ics.uci.edu/dataset/502/online%2Bretail%2Bii
- License: CC BY 4.0

Run `make data` to download the 43.5 MB archive into `data/raw/`. The raw workbook is
ignored by Git.

`data/reference/` holds small published result tables copied from the companion
[inventory-replenishment-optimization](https://github.com/nacapule/inventory-replenishment-optimization)
project (policy comparison, SKU decisions, forecast backtest). They feed the report's
fulfillment page and are committed here so the model refreshes offline.
