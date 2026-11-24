-- =====================================================================
-- Script 3: JSON Ingestion and Semi-Structured Flattening (pedidos_*.json)
-- Project: Café Andino
-- Author: SQL Engineer Agent
-- Description: Ingests raw JSON with VARIANT and creates flattened analytics views.
-- Governance Notice: Review before executing.
-- =====================================================================

USE WAREHOUSE AGENTTEST;
USE DATABASE CAFE_ANDINO;
USE SCHEMA RAW;

-- 1. Raw Landing Table for Semi-Structured JSON Orders
CREATE TABLE IF NOT EXISTS CAFE_ANDINO.RAW.PEDIDOS_RAW (
    RAW_RECORD         VARIANT,
    METADATA_LOAD_TIME TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    METADATA_FILENAME  VARCHAR(255)
);

-- 2. JSON File Format
-- Important: STRIP_OUTER_ARRAY = TRUE is required to unpack the root JSON array [...]
CREATE OR REPLACE FILE FORMAT CAFE_ANDINO.RAW.JSON_FORMAT_PEDIDOS
    TYPE = 'JSON'
    STRIP_OUTER_ARRAY = TRUE
    IGNORE_UTF8_ERRORS = FALSE;

-- 3. Internal Stage for JSON Files
CREATE STAGE IF NOT EXISTS CAFE_ANDINO.RAW.STAGE_PEDIDOS
    FILE_FORMAT = CAFE_ANDINO.RAW.JSON_FORMAT_PEDIDOS
    COMMENT = 'Internal stage for online channel JSON orders (e.g., pedidos_1.json, pedidos_2.json)';

-- 4. Initial Ingestion of pedidos_1.json
COPY INTO CAFE_ANDINO.RAW.PEDIDOS_RAW (
    RAW_RECORD,
    METADATA_LOAD_TIME,
    METADATA_FILENAME
)
FROM (
    SELECT
        $1,
        CURRENT_TIMESTAMP(),
        METADATA$FILENAME
    FROM @CAFE_ANDINO.RAW.STAGE_PEDIDOS/pedidos_1.json
)
FILE_FORMAT = (FORMAT_NAME = CAFE_ANDINO.RAW.JSON_FORMAT_PEDIDOS)
ON_ERROR = 'CONTINUE';

-- 5. Flattened Analytical View using LATERAL FLATTEN
-- Maps catalog prices in COP:
--   Café americano: $6,500
--   Croissant: $8,000
--   Capuchino: $9,000
CREATE OR REPLACE VIEW CAFE_ANDINO.ANALYTICS.V_PEDIDOS_ONLINE_FLATTENED AS
SELECT
    RAW_RECORD:pedido_id::NUMBER(38,0)         AS PEDIDO_ID,
    RAW_RECORD:fecha::DATE                     AS FECHA,
    RAW_RECORD:cliente.ciudad::VARCHAR(50)     AS CIUDAD,
    item.value:producto::VARCHAR(100)          AS PRODUCTO,
    item.value:cantidad::NUMBER(38,0)          AS CANTIDAD,
    CASE
        WHEN LOWER(item.value:producto::VARCHAR) LIKE '%americano%' THEN 6500.00
        WHEN LOWER(item.value:producto::VARCHAR) LIKE '%croissant%' THEN 8000.00
        WHEN LOWER(item.value:producto::VARCHAR) LIKE '%capu%'      THEN 9000.00
        ELSE 0.00
    END                                        AS PRECIO_UNITARIO,
    (item.value:cantidad::NUMBER(38,0) *
     CASE
        WHEN LOWER(item.value:producto::VARCHAR) LIKE '%americano%' THEN 6500.00
        WHEN LOWER(item.value:producto::VARCHAR) LIKE '%croissant%' THEN 8000.00
        WHEN LOWER(item.value:producto::VARCHAR) LIKE '%capu%'      THEN 9000.00
        ELSE 0.00
     END)                                      AS TOTAL_LINEA_COP,
    METADATA_FILENAME                          AS ORIGEN_ARCHIVO,
    METADATA_LOAD_TIME                         AS FECHA_CARGA
FROM CAFE_ANDINO.RAW.PEDIDOS_RAW,
LATERAL FLATTEN(INPUT => RAW_RECORD:items) item;
