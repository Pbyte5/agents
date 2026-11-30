-- =====================================================================
-- 05_incremental.sql — Part 4: Stream, Task & Dynamic Table Pipeline
-- Project: Café Andino (Account Objects: WH_LOAD, STAGE)
-- Consolidates:
--   bad/snowpipe_stream.sql (lines 71-290)
--   bad/fix.sql (deduplicated TASK_HISTORY & SHOW_INITIAL_ROWS recovery)
--   bad/upload.sql (lines 61-95)
-- Governance: Human authorization required before executing DELETE/ALTER
--             or resuming/running tasks and dynamic tables.
-- =====================================================================

USE WAREHOUSE WH_LOAD;
USE DATABASE CAFE_ANDINO;

-- ---------------------------------------------------------------------
-- 1. Create Stream on RAW.PEDIDOS (must exist BEFORE pedidos_3.json arrives)
-- Tip: If pedidos_3.json was already loaded before creating the stream,
--      use AT (TIMESTAMP => ...) or SHOW_INITIAL_ROWS = TRUE so pending
--      rows are captured once without losing history.
-- ---------------------------------------------------------------------
CREATE STREAM IF NOT EXISTS CAFE_ANDINO.RAW.STRM_PEDIDOS
    ON TABLE CAFE_ANDINO.RAW.PEDIDOS
    APPEND_ONLY = TRUE
    COMMENT     = 'CDC stream capturing newly inserted JSON orders in RAW.PEDIDOS';

-- ---------------------------------------------------------------------
-- 2. Transactional Task: replaces returning PEDIDO_IDs (never sums)
-- ---------------------------------------------------------------------
CREATE TASK IF NOT EXISTS CAFE_ANDINO.STAGE.TASK_PEDIDOS_DETALLE
    WAREHOUSE = WH_LOAD
    SCHEDULE  = '5 MINUTE'
    COMMENT   = 'Incremental task loading new/corrected orders from RAW.STRM_PEDIDOS into STAGE'
    WHEN SYSTEM$STREAM_HAS_DATA('CAFE_ANDINO.RAW.STRM_PEDIDOS')
AS
BEGIN
    BEGIN TRANSACTION;

    -- Remove prior rows for returning PEDIDO_IDs so updates replace cleanly
    DELETE FROM CAFE_ANDINO.STAGE.PEDIDOS_DETALLE
    WHERE PEDIDO_ID IN (
        SELECT DISTINCT DOCUMENTO:pedido_id::NUMBER(38,0)
        FROM CAFE_ANDINO.RAW.STRM_PEDIDOS
        WHERE METADATA$ACTION = 'INSERT'
    );

    DELETE FROM CAFE_ANDINO.STAGE.PEDIDOS_SIN_ITEMS
    WHERE PEDIDO_ID IN (
        SELECT DISTINCT DOCUMENTO:pedido_id::NUMBER(38,0)
        FROM CAFE_ANDINO.RAW.STRM_PEDIDOS
        WHERE METADATA$ACTION = 'INSERT'
    );

    -- Insert cleaned, flattened items
    INSERT INTO CAFE_ANDINO.STAGE.PEDIDOS_DETALLE (
        PEDIDO_ID, FECHA, ID_CLIENTE, CIUDAD, PRODUCTO, CANTIDAD, PRECIO, TOTAL_LINEA
    )
    WITH CLIENTES_DEDUP AS (
        SELECT ID_CLIENTE, CIUDAD
        FROM CAFE_ANDINO.RAW.CLIENTES
        QUALIFY ROW_NUMBER() OVER (
            PARTITION BY ID_CLIENTE
            ORDER BY FECHA_CARGA DESC NULLS LAST
        ) = 1
    ),
    PEDIDOS_ULTIMA_VERSION AS (
        SELECT DOCUMENTO, ARCHIVO_ORIGEN, FECHA_CARGA
        FROM CAFE_ANDINO.RAW.STRM_PEDIDOS
        WHERE METADATA$ACTION = 'INSERT'
        QUALIFY ROW_NUMBER() OVER (
            PARTITION BY DOCUMENTO:pedido_id::NUMBER(38,0)
            ORDER BY FECHA_CARGA DESC NULLS LAST
        ) = 1
    ),
    PEDIDOS_NORMALIZADOS AS (
        SELECT
            p.DOCUMENTO:pedido_id::NUMBER(38,0)                            AS PEDIDO_ID,
            COALESCE(
                TRY_TO_DATE(p.DOCUMENTO:fecha::VARCHAR, 'YYYY-MM-DD'),
                TRY_TO_DATE(p.DOCUMENTO:fecha::VARCHAR, 'DD/MM/YYYY')
            )                                                              AS FECHA,
            p.DOCUMENTO:id_cliente::NUMBER(38,0)                           AS ID_CLIENTE,
            COALESCE(
                NULLIF(TRIM(p.DOCUMENTO:cliente:ciudad::VARCHAR), ''),
                c.CIUDAD
            )                                                              AS CIUDAD,
            item.value:producto::VARCHAR(100)                              AS PRODUCTO,
            TRY_TO_NUMBER(TRIM(item.value:cantidad::VARCHAR))::NUMBER(38,0) AS CANTIDAD,
            TRY_TO_DECIMAL(TRIM(item.value:precio::VARCHAR), 12, 2)        AS PRECIO
        FROM PEDIDOS_ULTIMA_VERSION AS p
        LEFT JOIN CLIENTES_DEDUP AS c
            ON p.DOCUMENTO:id_cliente::NUMBER(38,0) = c.ID_CLIENTE,
        LATERAL FLATTEN(INPUT => p.DOCUMENTO:items) AS item
    )
    SELECT
        PEDIDO_ID, FECHA, ID_CLIENTE, CIUDAD, PRODUCTO, CANTIDAD, PRECIO,
        (CANTIDAD * PRECIO)::NUMBER(14,2) AS TOTAL_LINEA
    FROM PEDIDOS_NORMALIZADOS;

    -- Quarantine orders with empty/missing items
    INSERT INTO CAFE_ANDINO.STAGE.PEDIDOS_SIN_ITEMS (
        PEDIDO_ID, FECHA, ID_CLIENTE, CIUDAD, MOTIVO, ARCHIVO_ORIGEN, FECHA_CARGA
    )
    WITH CLIENTES_DEDUP AS (
        SELECT ID_CLIENTE, CIUDAD
        FROM CAFE_ANDINO.RAW.CLIENTES
        QUALIFY ROW_NUMBER() OVER (
            PARTITION BY ID_CLIENTE
            ORDER BY FECHA_CARGA DESC NULLS LAST
        ) = 1
    ),
    PEDIDOS_ULTIMA_VERSION AS (
        SELECT DOCUMENTO, ARCHIVO_ORIGEN, FECHA_CARGA
        FROM CAFE_ANDINO.RAW.STRM_PEDIDOS
        WHERE METADATA$ACTION = 'INSERT'
        QUALIFY ROW_NUMBER() OVER (
            PARTITION BY DOCUMENTO:pedido_id::NUMBER(38,0)
            ORDER BY FECHA_CARGA DESC NULLS LAST
        ) = 1
    )
    SELECT
        p.DOCUMENTO:pedido_id::NUMBER(38,0)   AS PEDIDO_ID,
        COALESCE(
            TRY_TO_DATE(p.DOCUMENTO:fecha::VARCHAR, 'YYYY-MM-DD'),
            TRY_TO_DATE(p.DOCUMENTO:fecha::VARCHAR, 'DD/MM/YYYY')
        )                                     AS FECHA,
        p.DOCUMENTO:id_cliente::NUMBER(38,0)  AS ID_CLIENTE,
        COALESCE(
            NULLIF(TRIM(p.DOCUMENTO:cliente:ciudad::VARCHAR), ''),
            c.CIUDAD
        )                                     AS CIUDAD,
        'Pedido sin items (items vacio o nulo)' AS MOTIVO,
        p.ARCHIVO_ORIGEN,
        p.FECHA_CARGA
    FROM PEDIDOS_ULTIMA_VERSION AS p
    LEFT JOIN CLIENTES_DEDUP AS c
        ON p.DOCUMENTO:id_cliente::NUMBER(38,0) = c.ID_CLIENTE
    WHERE COALESCE(ARRAY_SIZE(p.DOCUMENTO:items), 0) = 0;

    COMMIT;
END;

-- ---------------------------------------------------------------------
-- 3. Dynamic Table ANALYTICS.RESUMEN_DIARIO
--    TARGET_LAG = '5 minutes' matches TASK_PEDIDOS_DETALLE's 5-min cadence
--    to stay near-real-time without waking WH_LOAD needlessly when idle.
-- ---------------------------------------------------------------------
CREATE DYNAMIC TABLE IF NOT EXISTS CAFE_ANDINO.ANALYTICS.RESUMEN_DIARIO
    TARGET_LAG = '5 minutes'
    WAREHOUSE  = WH_LOAD
    COMMENT    = 'Daily summary of units and revenue by city and product from STAGE.PEDIDOS_DETALLE'
AS
SELECT
    FECHA,
    CIUDAD,
    PRODUCTO,
    SUM(CANTIDAD)::NUMBER(38,0)    AS UNIDADES,
    SUM(TOTAL_LINEA)::NUMBER(16,2) AS INGRESOS
FROM CAFE_ANDINO.STAGE.PEDIDOS_DETALLE
GROUP BY FECHA, CIUDAD, PRODUCTO;

-- ---------------------------------------------------------------------
-- 4. Load pedidos_3.json & Run Pipeline (Governance Gate Required)
-- ---------------------------------------------------------------------
-- Human Upload Step:
-- PUT file://C:/Users/Coder/Documents/agents/data/sample/pedidos_3.json @CAFE_ANDINO.RAW.STAGE_PEDIDOS_PIPE AUTO_COMPRESS = TRUE;

-- Governance Gate (Human Authorization Required):
-- ALTER PIPE CAFE_ANDINO.RAW.PIPE_PEDIDOS REFRESH;
-- ALTER TASK CAFE_ANDINO.STAGE.TASK_PEDIDOS_DETALLE RESUME;
-- EXECUTE TASK CAFE_ANDINO.STAGE.TASK_PEDIDOS_DETALLE;
-- ALTER DYNAMIC TABLE CAFE_ANDINO.ANALYTICS.RESUMEN_DIARIO REFRESH;

-- ---------------------------------------------------------------------
-- 5. Read-Only Verification: Stream, Orders 102 & 107, Dynamic Table, Task History
-- ---------------------------------------------------------------------
SELECT SYSTEM$STREAM_HAS_DATA('CAFE_ANDINO.RAW.STRM_PEDIDOS') AS STREAM_TIENE_DATOS;

SELECT
    DOCUMENTO:pedido_id::NUMBER(38,0) AS PEDIDO_ID,
    ARCHIVO_ORIGEN,
    FECHA_CARGA,
    DOCUMENTO:items[0]:cantidad       AS CANTIDAD_RAW
FROM CAFE_ANDINO.RAW.PEDIDOS
WHERE DOCUMENTO:pedido_id::NUMBER(38,0) IN (102, 107)
ORDER BY PEDIDO_ID, FECHA_CARGA DESC;

SELECT
    PEDIDO_ID, FECHA, ID_CLIENTE, CIUDAD, PRODUCTO, CANTIDAD, PRECIO, TOTAL_LINEA
FROM CAFE_ANDINO.STAGE.PEDIDOS_DETALLE
WHERE PEDIDO_ID IN (102, 107)
ORDER BY PEDIDO_ID, PRODUCTO;

SELECT
    FECHA, CIUDAD, PRODUCTO, UNIDADES, INGRESOS
FROM CAFE_ANDINO.ANALYTICS.RESUMEN_DIARIO
ORDER BY FECHA, CIUDAD, PRODUCTO;

SELECT
    NAME,
    STATE,
    SCHEDULED_TIME,
    QUERY_START_TIME,
    COMPLETED_TIME,
    ERROR_CODE,
    ERROR_MESSAGE
FROM TABLE(CAFE_ANDINO.INFORMATION_SCHEMA.TASK_HISTORY(
    SCHEDULED_TIME_RANGE_START => DATEADD('HOUR', -24, CURRENT_TIMESTAMP()),
    TASK_NAME                  => 'TASK_PEDIDOS_DETALLE'
))
ORDER BY SCHEDULED_TIME DESC;

-- ---------------------------------------------------------------------
-- 6. Suspend Task & Dynamic Table at End of Testing (Governance Gate)
-- ---------------------------------------------------------------------
-- ALTER TASK CAFE_ANDINO.STAGE.TASK_PEDIDOS_DETALLE SUSPEND;
-- ALTER DYNAMIC TABLE CAFE_ANDINO.ANALYTICS.RESUMEN_DIARIO SUSPEND;
