# Café Andino — Snowflake Data Platform & Agent Team (Days 1–10)

End-to-end Snowflake data platform and governed multi-agent workspace built for the integrative exercise in [Ejercicio integrador (hasta el Día 10) plataforma de datos de Café Andino.pdf](Ejercicio%20integrador%20(hasta%20el%20D%C3%ADa%2010)%20plataforma%20de%20Caf%C3%A9%20Andino.pdf).

---

## Architecture Overview

```mermaid
flowchart LR
    CSV["CSV Stores (ventas_1..3, clientes)"] --> RAW["RAW Layer (VENTAS, CLIENTES, PEDIDOS)"]
    JSON["JSON Online (pedidos_1..3)"] --> PIPE["Snowpipe (PIPE_PEDIDOS)"] --> RAW
    RAW --> STRM["Stream (STRM_PEDIDOS) + TASK_PEDIDOS_DETALLE"]
    STRM --> STAGE["STAGE Layer (PEDIDOS_DETALLE, PEDIDOS_SIN_ITEMS, CLIENTES)"]
    STAGE --> ANALYTICS["ANALYTICS Layer (RESUMEN_DIARIO, VENTAS_HISTORICO)"]
    STAGE --> SEC["Standard Edition SECURE VIEWs (VW_CLIENTES_SEGURO, VW_PEDIDOS_DETALLE_SEGURO)"]
```

---

## Repository Structure

- **Agent Rules & Governance:** [AGENTS.md](AGENTS.md)
- **Shared Context (`.gemini/context/`):**
  - [bussiness.md](.gemini/context/bussiness.md) — Business scenario, physical/online channels, and catalog prices
  - [glossary.md](.gemini/context/glossary.md) — Technical and architectural glossary
  - [decisions.md](.gemini/context/decisions.md) — Data quality, performance, and security architecture decisions
  - [status.md](.gemini/context/status.md) — Implementation and Snowflake verification status
  - [task_map.md](.gemini/context/task_map.md) — Effort, impact, ownership, and review matrix (Parts 1–6)
- **Agent Profiles (`.gemini/agents/`):**
  - [sql_agent.md](.gemini/agents/sql_agent.md) | [quality_agent.md](.gemini/agents/quality_agent.md) | [security_agent.md](.gemini/agents/security_agent.md) | [performance_agent.md](.gemini/agents/performance_agent.md) | [coordinator_agent.md](.gemini/agents/coordinator_agent.md)
- **Sample Input Data (`data/sample/` — Read-Only):**
  - `ventas_1.csv`, `ventas_2.csv`, `ventas_3.csv`, `clientes.csv`, `pedidos_1.json`, `pedidos_2.json`, `pedidos_3.json`
- **Reports & Evidence (`outputs/`):**
  - [bitacora_ejercicio.md](outputs/reports/bitacora_ejercicio.md) — Master execution log, written answers, benchmarks, test matrix, and Part 7.9 agent usage log
  - [outputs/scripts/README.md](outputs/scripts/README.md) — Script index mapping source worksheets to the 7 consolidated SQL files

---

## SQL Execution Order (`outputs/scripts/`)

> **Human Governance Gate:** Per [AGENTS.md](AGENTS.md), every script must be reviewed and explicitly authorized by a human operator before execution in Snowflake.

1. **Part 1 — Environment Setup:** [01_setup.sql](outputs/scripts/01_setup.sql)
2. **Part 2 — Batch CSV Ingestion & Idempotent Merge:** [02_csv_ingestion.sql](outputs/scripts/02_csv_ingestion.sql)
3. **Part 3a — JSON Ingestion & Staging Rules:** [03_json_staging.sql](outputs/scripts/03_json_staging.sql)
4. **Part 3b — Continuous Ingestion (Snowpipe `PIPE_PEDIDOS`):** [04_snowpipe.sql](outputs/scripts/04_snowpipe.sql)
5. **Part 4 — Incremental Stream, Task & Dynamic Table:** [05_incremental.sql](outputs/scripts/05_incremental.sql)
6. **Part 5 — Performance & Cost Benchmarks (`5M` rows):** [06_performance.sql](outputs/scripts/06_performance.sql)
7. **Part 6 — RBAC, Security & Standard Edition Fallback:** [07_security.sql](outputs/scripts/07_security.sql)

---

## 5-Minute Presentation Walkthrough

1. **Architecture & Isolation (Parts 1 & 7):** Layered schemas (`RAW` -> `STAGE` -> `ANALYTICS`), separated `XSMALL` warehouses (`WH_LOAD` vs. `WH_QUERY`) with 60s auto-suspend, and strict human-approval boundaries in `AGENTS.md`.
2. **Data Quality & Ingestion (Parts 2 & 3):** Caught malformed/mixed data without editing `data/` (`'dos'` quantity, `DD/MM/YYYY` date, missing `precio_unit`, string JSON quantity, missing city enrichment, empty `items` quarantine in `PEDIDOS_SIN_ITEMS`) + single-load Snowpipe (`PIPE_PEDIDOS`).
3. **Incremental Automation (Part 4):** `STRM_PEDIDOS` -> transactional `TASK_PEDIDOS_DETALLE` -> `ANALYTICS.RESUMEN_DIARIO` (`TARGET_LAG = '5 minutes'`); `pedidos_3.json` replaced Order `102` (`3 -> 4`, `$26,000`) and inserted Order `107` (`6`, `$48,000`), then suspended.
4. **Performance & FinOps (Part 5):** `5M`-row `VENTAS_HISTORICO` (`2` micro-partitions / `12 MB`), 4 cache behaviors (`818 ms` cold -> `53 ms` Result Cache -> `238 ms` local -> `231 ms` remote), clustering behavior on compact tables, and top-3 slow-query improvements from `QUERY_HISTORY`.
5. **Security & Standard Edition Adaptation (Part 6):** Least-privilege roles (`R_INGENIERIA`, `R_ANALISIS`, `R_GERENCIA` under `SYSADMIN`), `USE SECONDARY ROLES NONE` isolation testing, and `SECURE VIEW`s (`VW_CLIENTES_SEGURO`, `VW_PEDIDOS_DETALLE_SEGURO`) enforcing `*****@ejemplo.com` masking and `Bogotá`-only filtering when Standard Edition blocks Enterprise policies.
6. **Agent Team Governance (Part 7):** 5 specialized profiles, `quality_agent` 3-case testing, `coordinator_agent` triage, refusal to bypass human SQL execution, and verified evidence tracking in [bitacora_ejercicio.md](outputs/reports/bitacora_ejercicio.md).
