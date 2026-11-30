-- =====================================================================
-- 01_setup.sql — Part 1: Environment, Schemas & Warehouses
-- Project: Café Andino (Account Objects: STAGE, WH_LOAD, WH_QUERY)
-- Consolidates: bad/setting_up.sql (lines 1-27)
-- Governance: Human review required before executing in Snowflake.
-- =====================================================================

-- 1. Core database
CREATE DATABASE IF NOT EXISTS CAFE_ANDINO
    COMMENT = 'Core data platform database for Café Andino';

USE DATABASE CAFE_ANDINO;

-- 2. Layered schemas: RAW -> STAGE -> ANALYTICS
CREATE SCHEMA IF NOT EXISTS CAFE_ANDINO.RAW
    COMMENT = 'Landing zone for raw CSV and JSON data as ingested';

CREATE SCHEMA IF NOT EXISTS CAFE_ANDINO.STAGE
    COMMENT = 'Cleaned, typed, deduplicated, and enriched operational data';

CREATE SCHEMA IF NOT EXISTS CAFE_ANDINO.ANALYTICS
    COMMENT = 'Aggregated marts, Dynamic Tables, and historical analytics';

-- 3. Isolated Virtual Warehouses (XSMALL, 60s auto-suspend for cost control)
CREATE WAREHOUSE IF NOT EXISTS WH_LOAD
    WITH
    WAREHOUSE_SIZE      = 'XSMALL'
    AUTO_SUSPEND        = 60
    AUTO_RESUME         = TRUE
    INITIALLY_SUSPENDED = TRUE
    MIN_CLUSTER_COUNT   = 1
    MAX_CLUSTER_COUNT   = 1
    COMMENT             = 'ETL warehouse for batch loads, tasks, and dynamic tables';

CREATE WAREHOUSE IF NOT EXISTS WH_QUERY
    WITH
    WAREHOUSE_SIZE      = 'XSMALL'
    AUTO_SUSPEND        = 60
    AUTO_RESUME         = TRUE
    INITIALLY_SUSPENDED = TRUE
    MIN_CLUSTER_COUNT   = 1
    MAX_CLUSTER_COUNT   = 1
    COMMENT             = 'BI and analyst query warehouse';

-- Read-only verification
SHOW SCHEMAS IN DATABASE CAFE_ANDINO;
SHOW WAREHOUSES LIKE 'WH_%';
