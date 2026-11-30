# Architectural & Data Quality Decisions - Café Andino

This file records technical and business-rule decisions made across Parts 1–7 of the Café Andino platform exercise.

---

## Part 1 — Environment & Compute Isolation
- **Layered Schemas (`01_part1_environment_setup.sql`):** Created `CAFE_ANDINO` with `RAW` (landing as ingested), `STAGING` (cleaned, typed, deduplicated, enriched), and `ANALYTICS` (aggregated marts, Dynamic Tables, historical reporting).
- **Separate Virtual Warehouses (`01_part1_environment_setup.sql`):** Isolated `WH_CARGA` (loads and transformations) from `WH_CONSULTA` (BI/analyst queries), both configured as `XSMALL` with `AUTO_SUSPEND = 60`, `AUTO_RESUME = TRUE`, and `INITIALLY_SUSPENDED = TRUE` to control compute costs.

---

## Part 2 — Batch CSV Ingestion & Data Quality (`02_part2_csv_batch_ingestion.sql`)
- **CSV File Format (`FF_CSV_CAFE`):** Configured `SKIP_HEADER = 1`, `TRIM_SPACE = TRUE`, `NULL_IF = ('NULL', 'null', '')`, `EMPTY_FIELD_AS_NULL = TRUE`, and `ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE` so files with fewer columns (such as `ventas_3.csv` without `precio_unit`) can be staged and queried cleanly.
- **Handling `ventas_1.csv` Row 7 (`id_venta = 7`, `cantidad = 'dos'`):**
  - Validated first via `VALIDATION_MODE = 'RETURN_ERRORS'`.
  - Loaded with `ON_ERROR = 'CONTINUE'` so valid rows (1–6, 8) load into `RAW.VENTAS` while the malformed row (`id_venta = 7`) is rejected and subsequently supplied cleanly in `ventas_2.csv` (`cantidad = 2`).
- **Idempotency & Deduplication (`ventas_2.csv`, `id_venta = 7, 8`):**
  - Used `MERGE INTO CAFE_ANDINO.RAW.VENTAS` keyed on `ID_VENTA` with `WHEN NOT MATCHED THEN INSERT` (plus `QUALIFY ROW_NUMBER()` deduplication in the source subquery) so `id_venta = 8` is not duplicated, corrected `id_venta = 7` is inserted once, and re-running loads produces zero duplicate `ID_VENTA` rows.
- **Mixed Date Format (`ventas_2.csv`, `id_venta = 11`, `05/11/2026`):**
  - Normalized during `MERGE` using `COALESCE(TRY_TO_DATE(TRIM($2), 'YYYY-MM-DD'), TRY_TO_DATE(TRIM($2), 'DD/MM/YYYY'))` so `05/11/2026` is stored as `2026-11-05`.
- **Missing `precio_unit` (`ventas_3.csv`, `id_venta = 13..15`):**
  - Enriched `PRECIO_UNIT` via `LEFT JOIN` against `CAFE_ANDINO.RAW.VENTAS` matching `LOWER(TRIM(PRODUCTO))` on already-loaded sales of the same product.

---

## Part 3 — JSON Orders, Staging Rules & Snowpipe (`03_part3_json_raw_staging.sql`, `04_part3_snowpipe_pedidos.sql`)
- **JSON Format (`FF_JSON_PEDIDOS`):** Configured `STRIP_OUTER_ARRAY = TRUE` to unpack top-level JSON arrays (`[...]`) and `IGNORE_UTF8_ERRORS = FALSE`.
- **Order 102 (`cantidad = "3"` as string):** Normalized with `TRY_TO_NUMBER(TRIM(item.value:cantidad::VARCHAR))::NUMBER(38,0)` into numeric `CANTIDAD`.
- **Order 103 (empty `cliente: {}` missing `ciudad`):** Enriched via `COALESCE(NULLIF(TRIM(p.DOCUMENTO:cliente:ciudad::VARCHAR), ''), c.CIUDAD)` joined to deduplicated `RAW.CLIENTES` on `id_cliente`.
- **Order 104 (empty `items: []`):** Excluded from `STAGING.PEDIDOS_DETALLE` (inner `LATERAL FLATTEN`) and routed to quarantine table `STAGING.PEDIDOS_SIN_ITEMS` with `MOTIVO` and source audit metadata.
- **Snowpipe (`PIPE_PEDIDOS` on `STG_PEDIDOS_PIPE`):** Created with `AUTO_INGEST = FALSE` (required for internal stages; triggered by human-approved `ALTER PIPE ... REFRESH` or Snowpipe REST API).

---

## Part 4 — Incremental Processing (`05_part4_incremental_stream_task_dt.sql`)
- **Stream (`CAFE_ANDINO.RAW.STRM_PEDIDOS`):** Created with `APPEND_ONLY = TRUE` on `RAW.PEDIDOS` to track newly inserted orders incrementally.
- **Transactional Replace in `TASK_PEDIDOS_DETALLE`:** Wrapped `DELETE` + `INSERT` steps in `BEGIN TRANSACTION ... COMMIT` so all DML statements read the exact same stream snapshot and any returning `PEDIDO_ID` (such as corrected Order `102`) cleanly replaces all prior lines across `STAGING.PEDIDOS_DETALLE` and `STAGING.PEDIDOS_SIN_ITEMS` rather than summing quantities or leaving stale item rows.
- **Dynamic Table `TARGET_LAG` (`ANALYTICS.RESUMEN_DIARIO`):** Set `TARGET_LAG = '5 minutes'` on `WH_CARGA` to align with `TASK_PEDIDOS_DETALLE`'s 5-minute schedule—avoiding unnecessary warehouse wakes while keeping daily revenue summaries near-real-time.

---

## Part 5 — Performance & Cost Governance (`06_part5_performance_costs.sql`)
- **5M-Row Synthetic Benchmark (`ANALYTICS.VENTAS_HISTORICO`):** Generated 5,000,000 rows via `GENERATOR(ROWCOUNT => 5000000)`; Snowflake compressed the 6 low-cardinality columns down to `2` micro-partitions (~`12 MB`), demonstrating why `CLUSTER BY (FECHA)` yields `2 / 2` partitions without triggering unnecessary background reclustering on compact tables.
- **Scaling & Cost Discipline:** Verified `XSMALL` suffices for lightweight BI (`238 ms` without Result Cache); scale up (`SMALL`) only when queries spill to disk or show sustained compute queueing, and always revert to `XSMALL` and suspend warehouses (`WH_LOAD`, `WH_QUERY`) afterward.

---

## Part 6 — Security & Access Control (`07_part6_security_rbac.sql`)
- **Snowflake Edition & Fallback (Point 6.7):** Account confirmed on **Standard Edition** (Dynamic Data Masking and Row Access Policies require Enterprise Edition or higher). Instead of exposing unmasked base tables, enforce column-level email masking and row-level `Bogotá` filtering for `R_ANALISIS` through `SECURE VIEW`s (`CAFE_ANDINO.STAGE.VW_CLIENTES_SEGURO` and `CAFE_ANDINO.STAGE.VW_PEDIDOS_DETALLE_SEGURO`) using `CURRENT_ROLE()`, while revoking direct `SELECT` on `STAGE.CLIENTES`, `STAGE.PEDIDOS_DETALLE`, and `FUTURE TABLES` in `STAGE` from `R_ANALISIS`.
- **Secondary Roles Testing Rule:** When testing single-role isolation (`USE ROLE R_INGENIERIA` / `R_ANALISIS` / `R_GERENCIA`), run `USE SECONDARY ROLES NONE;` in the test session so `USE WAREHOUSE` and `SELECT` do not inherit privileges from `ACCOUNTADMIN` or sibling roles.
- *Clarification noted from coordinator triage:* Exercise spec restricts `R_ANALISIS` to `Bogotá` rows; if regional roles (e.g., Medellín) are later added, confirm whether to keep strict `R_ANALISIS` (`Bogotá`) or introduce city-specific roles.
