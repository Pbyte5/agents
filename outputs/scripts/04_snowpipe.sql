-- =====================================================================
-- 04_snowpipe.sql — Part 3 (Points 5-6): Continuous Ingestion via Snowpipe
-- Project: Café Andino (Account Objects: WH_LOAD, STAGE_PEDIDOS_PIPE)
-- Extracts: bad/snowpipe_stream.sql (lines 1-68)
-- Governance: Human review required before executing in Snowflake.
--             ALTER PIPE ... REFRESH requires explicit authorization.
-- =====================================================================

USE WAREHOUSE WH_LOAD;
USE DATABASE CAFE_ANDINO;
USE SCHEMA RAW;

-- ---------------------------------------------------------------------
-- 1. Create dedicated internal stage and Snowpipe PIPE_PEDIDOS
-- Note: AUTO_INGEST = FALSE is required for internal stages; trigger
--       ingestion via Snowpipe REST API or ALTER PIPE ... REFRESH.
-- ---------------------------------------------------------------------
CREATE STAGE IF NOT EXISTS CAFE_ANDINO.RAW.STAGE_PEDIDOS_PIPE
    FILE_FORMAT = CAFE_ANDINO.RAW.FF_JSON_PEDIDOS
    COMMENT     = 'Dedicated internal stage for continuous Snowpipe ingestion into RAW.PEDIDOS';

CREATE PIPE IF NOT EXISTS CAFE_ANDINO.RAW.PIPE_PEDIDOS
    AUTO_INGEST = FALSE
    COMMENT     = 'Snowpipe loading incoming JSON files from STAGE_PEDIDOS_PIPE into RAW.PEDIDOS'
AS
COPY INTO CAFE_ANDINO.RAW.PEDIDOS (
    DOCUMENTO,
    ARCHIVO_ORIGEN,
    FECHA_CARGA
)
FROM (
    SELECT
        $1::VARIANT,
        METADATA$FILENAME,
        CURRENT_TIMESTAMP()::TIMESTAMP_NTZ
    FROM @CAFE_ANDINO.RAW.STAGE_PEDIDOS_PIPE
)
FILE_FORMAT = (FORMAT_NAME = 'CAFE_ANDINO.RAW.FF_JSON_PEDIDOS')
ON_ERROR    = 'CONTINUE';

-- Human Upload Step (SnowSQL or Snowsight UI):
-- PUT file://C:/Users/Coder/Documents/agents/data/sample/pedidos_2.json @CAFE_ANDINO.RAW.STAGE_PEDIDOS_PIPE AUTO_COMPRESS = TRUE;

-- Governance Gate (Requires Human Authorization):
-- ALTER PIPE CAFE_ANDINO.RAW.PIPE_PEDIDOS REFRESH;

-- ---------------------------------------------------------------------
-- 2. Verify arrived orders, Pipe Status, and single-load COPY_HISTORY
-- ---------------------------------------------------------------------
SELECT
    DOCUMENTO:pedido_id::NUMBER(38,0)      AS PEDIDO_ID,
    DOCUMENTO:fecha::DATE                  AS FECHA,
    DOCUMENTO:id_cliente::NUMBER(38,0)     AS ID_CLIENTE,
    DOCUMENTO:cliente:ciudad::VARCHAR(100) AS CIUDAD,
    ARRAY_SIZE(DOCUMENTO:items)            AS NUM_ITEMS,
    ARCHIVO_ORIGEN,
    FECHA_CARGA
FROM CAFE_ANDINO.RAW.PEDIDOS
ORDER BY PEDIDO_ID;

SELECT SYSTEM$PIPE_STATUS('CAFE_ANDINO.RAW.PIPE_PEDIDOS') AS ESTADO_PIPE;

SELECT
    FILE_NAME,
    STAGE_LOCATION,
    PIPE_NAME,
    STATUS,
    ROW_COUNT,
    ROW_PARSED,
    ERROR_COUNT,
    FIRST_ERROR_MESSAGE,
    LAST_LOAD_TIME
FROM TABLE(CAFE_ANDINO.INFORMATION_SCHEMA.COPY_HISTORY(
    TABLE_NAME => 'CAFE_ANDINO.RAW.PEDIDOS',
    START_TIME => DATEADD('HOUR', -24, CURRENT_TIMESTAMP())
))
ORDER BY LAST_LOAD_TIME DESC;

-- Table-level single-load audit
SELECT
    ARCHIVO_ORIGEN,
    COUNT(*)                                    AS FILAS_EN_TABLA,
    COUNT(DISTINCT DOCUMENTO:pedido_id::NUMBER) AS PEDIDOS_UNICOS,
    MIN(FECHA_CARGA)                            AS PRIMERA_CARGA,
    MAX(FECHA_CARGA)                            AS ULTIMA_CARGA
FROM CAFE_ANDINO.RAW.PEDIDOS
GROUP BY ARCHIVO_ORIGEN
ORDER BY PRIMERA_CARGA;
