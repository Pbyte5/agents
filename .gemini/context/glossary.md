# Technical and Business Glossary

- Layered Architecture (RAW, STAGING, ANALYTICS): Data organization across three schemas inside CAFE_ANDINO. RAW stores incoming data as-is; STAGING holds cleaned, typed, and deduplicated data; ANALYTICS exposes aggregated tables optimized for executive reporting.

- Virtual Warehouse (WH_CARGA, WH_CONSULTA): Independent compute clusters responsible for executing queries and data loads. They are separated to isolate performance between ETL jobs and user queries, configured with 60-second auto-suspend to control costs.

- Internal Stage: A storage location managed inside Snowflake where flat files (CSV and JSON) are temporarily uploaded before being ingested into RAW layer tables.

- VARIANT: A semi-structured Snowflake data type used in RAW.PEDIDOS to store full JSON documents without enforcing a rigid schema upfront, allowing queries over nested attributes and arrays.

- Snowpipe (PIPE_PEDIDOS): A serverless, continuous ingestion service that detects new files in a stage and automatically loads them into RAW.PEDIDOS in micro-batches, preventing duplicates via file load history.

- Stream: A Change Data Capture (CDC) object created on RAW.PEDIDOS that tracks only newly inserted rows since the last read, enabling incremental processing.

- Task (TASK_PEDIDOS_DETALLE): A native scheduler that runs SQL logic every 5 minutes using WH_CARGA, triggered only when the associated stream holds pending records to process into STAGING.

- Dynamic Table (ANALYTICS.RESUMEN_DIARIO): A declarative table that keeps the daily summary of units and revenue up to date from STAGING.PEDIDOS_DETALLE, refreshing automatically based on a defined target lag.

- Governance Policies (Masking and Row-Access): Security controls applied at the column level (Masking Policy to hide customer emails by role) and at the record level (Row Access Policy to restrict R_ANALISIS strictly to Bogotá data).