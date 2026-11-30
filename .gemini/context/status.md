# Project Status - Café Andino

**Last Updated:** 2026-11-30  
**Reference:** `Ejercicio integrador (hasta el Día 10) plataforma de datos de Café Andino.pdf`

---

## 1. Summary by Exercise Part

| Part | Topic | SQL / Artifact Status | Snowflake Verification Status |
| :--- | :--- | :--- | :--- |
| **Part 1 (Days 1–2)** | Environment (`CAFE_ANDINO`, `RAW`/`STAGE`/`ANALYTICS`, `WH_LOAD`/`WH_QUERY`) + written explanation | Scripted in `outputs/scripts/01_setup.sql` | Implemented in Snowflake; `SHOW SCHEMAS`/`SHOW WAREHOUSES` paste pending in `bitacora_ejercicio.md` |
| **Part 2 (Days 3–5)** | Batch CSV (`RAW.VENTAS`, `RAW.CLIENTES`, `FF_CSV_CAFE_ANDINO`, `STAGE_VENTAS`, `STAGE_CLIENTES`) | Scripted in `outputs/scripts/02_csv_ingestion.sql` | Implemented (`RAW.CLIENTES` 5 rows verified via Part 6); `RAW.VENTAS` proof counts pending paste |
| **Part 3 (Days 6–7)** | JSON & Snowpipe (`RAW.PEDIDOS`, `STAGE_PEDIDOS`, `STAGE.PEDIDOS_DETALLE`, `STAGE.PEDIDOS_SIN_ITEMS`, `STAGE_PEDIDOS_PIPE`, `PIPE_PEDIDOS`) | Scripted in `outputs/scripts/03_json_staging.sql` and `outputs/scripts/04_snowpipe.sql` | `SYSTEM$PIPE_STATUS` logged (`RUNNING`, `pedidos_3.json` ingested); `COPY_HISTORY` output pending paste into `bitacora_ejercicio.md` |
| **Part 4 (Day 8)** | Incremental Processing (Stream `RAW.STRM_PEDIDOS`, `TASK_PEDIDOS_DETALLE`, `ANALYTICS.RESUMEN_DIARIO`, `pedidos_3.json`) | Scripted in `outputs/scripts/05_incremental.sql` | **Verified** (`STAGE.PEDIDOS_DETALLE` shows `102` = `4` / `26000.00` & `107` = `6` / `48000.00`; `TASK_HISTORY` `SUCCEEDED`; task & dynamic table suspended) |
| **Part 5 (Day 9)** | Performance & Costs (`ANALYTICS.VENTAS_HISTORICO`, cache tests, `XSMALL` vs. `SMALL`, `CLUSTER BY (fecha)`, slow query audit) | Scripted in `outputs/scripts/06_performance.sql` (`WH_QUERY` / `WH_LOAD`) | **Verified** (`5M` rows = `2` partitions / `12 MB`; 4 cache runs `818/53/238/231 ms`; `CLUSTER BY (FECHA)` applied; top-3 `QUERY_HISTORY` logged; `WH_QUERY` & `WH_LOAD` suspended) |
| **Part 6 (Day 10)** | Security & RBAC (`R_INGENIERIA`, `R_ANALISIS`, `R_GERENCIA`, `STAGE.CLIENTES`, Standard Edition `SECURE VIEW`s, audit & Edition check) | Scripted in `outputs/scripts/07_security.sql` | **Verified** (Standard Edition `SECURE VIEW`s: `R_INGENIERIA` = 5 rows full email; `R_ANALISIS` = 2 `Bogotá` rows `*****@ejemplo.com`, `STAGE.CLIENTES` **Denied**; `WH_LOAD` & `WH_QUERY` suspended) |
| **Part 7 (Days 1–10)** | Agent Team (`AGENTS.md`, `.gemini/context/*`, `.gemini/agents/*`, test cases, usage log) | Profiles (`sql_agent`, `quality_agent`, `security_agent`, `performance_agent`, `coordinator_agent`), tests 7.6–7.8, and live subagent reviews complete | Verified (live `coordinator_agent` triage + `quality_agent` boundary refusal logged in `bitacora_ejercicio.md`) |

---

## 2. Script Inventory (`outputs/scripts/`)

### Active Consolidated Scripts (Match Deployed Snowflake Objects)
- `01_setup.sql` — Part 1 (Database, `RAW`/`STAGE`/`ANALYTICS`, `WH_LOAD`/`WH_QUERY`)
- `02_csv_ingestion.sql` — Part 2 (`RAW.VENTAS`, `RAW.CLIENTES`, `FF_CSV_CAFE_ANDINO`, `STAGE_VENTAS`, `STAGE_CLIENTES`)
- `03_json_staging.sql` — Part 3 Points 1–4 (`RAW.PEDIDOS`, `STAGE.PEDIDOS_DETALLE`, `STAGE.PEDIDOS_SIN_ITEMS`)
- `04_snowpipe.sql` — Part 3 Points 5–6 (`STAGE_PEDIDOS_PIPE`, `PIPE_PEDIDOS`, `COPY_HISTORY`)
- `05_incremental.sql` — Part 4 (`STRM_PEDIDOS`, `TASK_PEDIDOS_DETALLE`, `ANALYTICS.RESUMEN_DIARIO`)
- `06_performance.sql` — Part 5 (`ANALYTICS.VENTAS_HISTORICO`, cache/clustering/query audit)
- `07_security.sql` — Part 6 (Roles, `FUTURE` grants, `STAGE.CLIENTES`, Standard Edition `SECURE VIEW`s)
- `README.md` — Script mapping index

---

## 3. Immediate Next Actions
1. All Parts 1–7 are implemented and logged in `outputs/reports/bitacora_ejercicio.md` with `TASK_PEDIDOS_DETALLE`, `RESUMEN_DIARIO`, `WH_LOAD`, and `WH_QUERY` suspended.
2. Optional human-authorized hardening/close-out: drop unused `CLUSTER BY (FECHA)` on `VENTAS_HISTORICO`, revoke `FUTURE VIEWS` / `PEDIDOS_SIN_ITEMS` from `R_ANALISIS`, and paste any remaining `SHOW GRANTS` / `COPY_HISTORY` / `3+3` outputs into `bitacora_ejercicio.md`.
