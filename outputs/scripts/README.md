# `outputs/scripts/` — Consolidated Snowflake Scripts

All 9 original Snowsight worksheets were consolidated into **7 sequential, duplicate-free scripts** using short, descriptive names—without altering any SQL logic or object definitions deployed in Snowflake.

---

## Script Order & Source Mapping

| Script (`outputs/scripts/`) | Part | Consolidates From Original Worksheets | What Was Cleaned |
| :--- | :--- | :--- | :--- |
| [01_setup.sql](01_setup.sql) | Part 1 | `setting_up.sql` (lines 1–27) | Isolated DB (`CAFE_ANDINO`), schemas (`RAW`, `STAGE`, `ANALYTICS`), and warehouses (`WH_LOAD`, `WH_QUERY`); standardized `--` comments. |
| [02_csv_ingestion.sql](02_csv_ingestion.sql) | Part 2 | `setting_up.sql` (`VENTAS`, `CLIENTES`), `file_format-stage.sql`, `ingestion.sql`, `upload.sql` (`CLIENTES`), `proof_queries.sql` | Grouped CSV tables, `FF_CSV_CAFE_ANDINO`, stages, `ventas_1..3` + `clientes` loads, and proof queries; removed duplicate `ventas_1.csv` `COPY INTO`. |
| [03_json_staging.sql](03_json_staging.sql) | Part 3 (1–4) | `setting_up.sql` (lines 51–254), `upload.sql` (`pedidos_1.json`) | Grouped `RAW.PEDIDOS`, `FF_JSON_PEDIDOS`, `STAGE_PEDIDOS`, `pedidos_1.json` load, `STAGE.PEDIDOS_DETALLE`, `STAGE.PEDIDOS_SIN_ITEMS`, `MERGE`s, and checks. |
| [04_snowpipe.sql](04_snowpipe.sql) | Part 3 (5–6) | `snowpipe_stream.sql` (lines 1–68) | Separated `STAGE_PEDIDOS_PIPE`, `PIPE_PEDIDOS`, `SYSTEM$PIPE_STATUS`, `COPY_HISTORY`, and single-load audit. |
| [05_incremental.sql](05_incremental.sql) | Part 4 | `snowpipe_stream.sql` (lines 71–290), `fix.sql`, `upload.sql` (`102`/`107` checks) | Grouped `STRM_PEDIDOS`, `TASK_PEDIDOS_DETALLE`, `RESUMEN_DIARIO`, `TASK_HISTORY`, `102`/`107` verification, and `SUSPEND`; removed duplicate `TASK_HISTORY`. |
| [06_performance.sql](06_performance.sql) | Part 5 | `Analytics.sql` | Grouped `VENTAS_HISTORICO`, 2026 revenue query, `CLUSTER BY (FECHA)`, and `QUERY_HISTORY`; removed duplicated June query & clustering block. |
| [07_security.sql](07_security.sql) | Part 6 | `permissions.sql` | Grouped roles, grants, `STAGE.CLIENTES`, `3+3` tests, Standard Edition `SECURE VIEW`s, and `SUSPEND`; removed trailing `ACCOUNTADMIN`. |
