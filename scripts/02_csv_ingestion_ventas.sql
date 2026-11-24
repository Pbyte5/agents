-- =====================================================================
-- Script 2: CSV Ingestion for Physical Stores (ventas_*.csv)
-- Project: Café Andino
-- Author: SQL Engineer Agent
-- Description: DDL, File Format, Internal Stage, and COPY INTO with error handling.
-- Governance Notice: Review before executing. Human decision required for corrupted rows.
-- =====================================================================

USE WAREHOUSE AGENTTEST;
USE DATABASE CAFE_ANDINO;
USE SCHEMA RAW;

-- 1. Target Table DDL for Physical Store Sales
CREATE TABLE IF NOT EXISTS CAFE_ANDINO.RAW.VENTAS_TIENDAS (
    ID_VENTA         NUMBER(38,0),
    TIENDA           VARCHAR(50),
    FECHA            DATE,
    PRODUCTO         VARCHAR(100),
    CANTIDAD         NUMBER(38,0),
    PRECIO_UNITARIO  NUMBER(10,2),
    METADATA_LOAD_TIME TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    METADATA_FILENAME  VARCHAR(255)
);

-- 2. File Format for CSV Ingestion
CREATE OR REPLACE FILE FORMAT CAFE_ANDINO.RAW.CSV_FORMAT_VENTAS
    TYPE = 'CSV'
    FIELD_DELIMITER = ','
    SKIP_HEADER = 1
    NULL_IF = ('NULL', 'null', '')
    EMPTY_FIELD_AS_NULL = TRUE
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    TRIM_SPACE = TRUE
    ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE;

-- 3. Internal Stage for Uploading CSV files
CREATE STAGE IF NOT EXISTS CAFE_ANDINO.RAW.STAGE_VENTAS
    FILE_FORMAT = CAFE_ANDINO.RAW.CSV_FORMAT_VENTAS
    COMMENT = 'Internal stage for physical store CSV reports (e.g., ventas_1.csv)';

-- Note for Human Operator:
-- Upload file via Snowsight UI or SnowSQL PUT:
-- PUT file:///path/to/data/ventas_1.csv @CAFE_ANDINO.RAW.STAGE_VENTAS AUTO_COMPRESS=TRUE;

-- 4. Data Quality & Error Handling Decision (corrupted row id_venta=7)
-- ---------------------------------------------------------------------
-- Option A (Inspection / Dry-Run):
-- Inspect errors without loading data:
-- COPY INTO CAFE_ANDINO.RAW.VENTAS_TIENDAS
-- FROM @CAFE_ANDINO.RAW.STAGE_VENTAS
-- VALIDATION_MODE = 'RETURN_ERRORS';

-- Option B (Load Valid Records, Skip Corruptions):
-- Recommended if business policy accepts discarding invalid records:
COPY INTO CAFE_ANDINO.RAW.VENTAS_TIENDAS (
    ID_VENTA,
    TIENDA,
    FECHA,
    PRODUCTO,
    CANTIDAD,
    PRECIO_UNITARIO,
    METADATA_LOAD_TIME,
    METADATA_FILENAME
)
FROM (
    SELECT
        $1::NUMBER(38,0),
        $2::VARCHAR(50),
        $3::DATE,
        $4::VARCHAR(100),
        $5::NUMBER(38,0),
        $6::NUMBER(10,2),
        CURRENT_TIMESTAMP(),
        METADATA$FILENAME
    FROM @CAFE_ANDINO.RAW.STAGE_VENTAS
)
FILE_FORMAT = (FORMAT_NAME = CAFE_ANDINO.RAW.CSV_FORMAT_VENTAS)
ON_ERROR = 'CONTINUE';

-- Option C (Strict Abort):
-- If the business decides corrupt rows must halt ingestion:
-- COPY INTO CAFE_ANDINO.RAW.VENTAS_TIENDAS
-- FROM @CAFE_ANDINO.RAW.STAGE_VENTAS
-- ON_ERROR = 'ABORT_STATEMENT';
