-- =====================================================================
-- 03_json_staging.sql — Part 3 (Points 1-4): JSON Ingestion & Staging Cleaning
-- Project: Café Andino (Account Objects: WH_LOAD, STAGE, STAGE_PEDIDOS)
-- Consolidates:
--   bad/setting_up.sql (lines 51-254)
--   bad/upload.sql (lines 42-56)
-- Governance: Human review required before executing in Snowflake.
-- =====================================================================

USE WAREHOUSE WH_LOAD;
USE DATABASE CAFE_ANDINO;
USE SCHEMA RAW;

-- ---------------------------------------------------------------------
-- 1. Raw landing table (VARIANT) + JSON File Format + Internal Stage
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS CAFE_ANDINO.RAW.PEDIDOS (
    DOCUMENTO       VARIANT        COMMENT 'Complete raw JSON order document',
    ARCHIVO_ORIGEN  VARCHAR(255)   COMMENT 'Source filename populated via METADATA$FILENAME',
    FECHA_CARGA     TIMESTAMP_NTZ  DEFAULT CURRENT_TIMESTAMP() COMMENT 'Load timestamp'
);

CREATE FILE FORMAT IF NOT EXISTS CAFE_ANDINO.RAW.FF_JSON_PEDIDOS
    TYPE              = 'JSON'
    STRIP_OUTER_ARRAY = TRUE
    IGNORE_UTF8_ERRORS = FALSE
    COMMENT           = 'JSON format for Café Andino online orders';

CREATE STAGE IF NOT EXISTS CAFE_ANDINO.RAW.STAGE_PEDIDOS
    FILE_FORMAT = CAFE_ANDINO.RAW.FF_JSON_PEDIDOS
    COMMENT     = 'Internal stage for manual/batch JSON order loads (pedidos_1.json)';

-- Human Upload Step (SnowSQL or Snowsight UI):
-- PUT file://C:/Users/Coder/Documents/agents/data/sample/pedidos_1.json @CAFE_ANDINO.RAW.STAGE_PEDIDOS AUTO_COMPRESS = TRUE;

-- ---------------------------------------------------------------------
-- 2. Load pedidos_1.json into RAW.PEDIDOS
-- ---------------------------------------------------------------------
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
    FROM @CAFE_ANDINO.RAW.STAGE_PEDIDOS
)
FILE_FORMAT = (FORMAT_NAME = 'CAFE_ANDINO.RAW.FF_JSON_PEDIDOS')
PATTERN     = '.*pedidos_1\\.json(\\.gz)?$'
ON_ERROR    = 'ABORT_STATEMENT';

-- ---------------------------------------------------------------------
-- 3. Create STAGE.PEDIDOS_DETALLE and STAGE.PEDIDOS_SIN_ITEMS
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS CAFE_ANDINO.STAGE.PEDIDOS_DETALLE (
    PEDIDO_ID    NUMBER(38,0)   COMMENT 'Order identifier',
    FECHA        DATE           COMMENT 'Order date',
    ID_CLIENTE   NUMBER(38,0)   COMMENT 'Customer identifier',
    CIUDAD       VARCHAR(100)   COMMENT 'Order city (enriched from RAW.CLIENTES if missing)',
    PRODUCTO     VARCHAR(100)   COMMENT 'Product name',
    CANTIDAD     NUMBER(38,0)   COMMENT 'Numeric quantity sold',
    PRECIO       NUMBER(12,2)   COMMENT 'Unit price in COP',
    TOTAL_LINEA  NUMBER(14,2)   COMMENT 'Line total (CANTIDAD * PRECIO)'
);

CREATE TABLE IF NOT EXISTS CAFE_ANDINO.STAGE.PEDIDOS_SIN_ITEMS (
    PEDIDO_ID       NUMBER(38,0)   COMMENT 'Order identifier with empty or missing items',
    FECHA           DATE           COMMENT 'Order date',
    ID_CLIENTE      NUMBER(38,0)   COMMENT 'Customer identifier',
    CIUDAD          VARCHAR(100)   COMMENT 'Order city (enriched from RAW.CLIENTES if missing)',
    MOTIVO          VARCHAR(255)   COMMENT 'Quarantine reason',
    ARCHIVO_ORIGEN  VARCHAR(255)   COMMENT 'Source filename from RAW.PEDIDOS',
    FECHA_CARGA     TIMESTAMP_NTZ  COMMENT 'Load timestamp from RAW.PEDIDOS'
);

-- ---------------------------------------------------------------------
-- 4. Flatten & clean pedidos_1.json into STAGE
--    - Order 102: string cantidad ("3") -> numeric 3 via TRY_TO_NUMBER
--    - Order 103: empty cliente: {} -> fallback to RAW.CLIENTES.CIUDAD
--    - Order 104: empty items: [] -> quarantined to STAGE.PEDIDOS_SIN_ITEMS
-- ---------------------------------------------------------------------
MERGE INTO CAFE_ANDINO.STAGE.PEDIDOS_DETALLE AS TGT
USING (
    WITH CLIENTES_DEDUP AS (
        SELECT ID_CLIENTE, CIUDAD
        FROM CAFE_ANDINO.RAW.CLIENTES
        QUALIFY ROW_NUMBER() OVER (
            PARTITION BY ID_CLIENTE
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
        FROM CAFE_ANDINO.RAW.PEDIDOS AS p
        LEFT JOIN CLIENTES_DEDUP AS c
            ON p.DOCUMENTO:id_cliente::NUMBER(38,0) = c.ID_CLIENTE,
        LATERAL FLATTEN(INPUT => p.DOCUMENTO:items) AS item
        WHERE p.ARCHIVO_ORIGEN ILIKE '%pedidos_1.json%'
    )
    SELECT
        PEDIDO_ID, FECHA, ID_CLIENTE, CIUDAD, PRODUCTO, CANTIDAD, PRECIO,
        (CANTIDAD * PRECIO)::NUMBER(14,2) AS TOTAL_LINEA
    FROM PEDIDOS_NORMALIZADOS
) AS SRC
    ON TGT.PEDIDO_ID = SRC.PEDIDO_ID
   AND TGT.PRODUCTO  = SRC.PRODUCTO
WHEN MATCHED THEN UPDATE SET
    TGT.FECHA       = SRC.FECHA,
    TGT.ID_CLIENTE  = SRC.ID_CLIENTE,
    TGT.CIUDAD      = SRC.CIUDAD,
    TGT.CANTIDAD    = SRC.CANTIDAD,
    TGT.PRECIO      = SRC.PRECIO,
    TGT.TOTAL_LINEA = SRC.TOTAL_LINEA
WHEN NOT MATCHED THEN INSERT (
    PEDIDO_ID, FECHA, ID_CLIENTE, CIUDAD, PRODUCTO, CANTIDAD, PRECIO, TOTAL_LINEA
) VALUES (
    SRC.PEDIDO_ID, SRC.FECHA, SRC.ID_CLIENTE, SRC.CIUDAD, SRC.PRODUCTO, SRC.CANTIDAD, SRC.PRECIO, SRC.TOTAL_LINEA
);

MERGE INTO CAFE_ANDINO.STAGE.PEDIDOS_SIN_ITEMS AS TGT
USING (
    WITH CLIENTES_DEDUP AS (
        SELECT ID_CLIENTE, CIUDAD
        FROM CAFE_ANDINO.RAW.CLIENTES
        QUALIFY ROW_NUMBER() OVER (
            PARTITION BY ID_CLIENTE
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
    FROM CAFE_ANDINO.RAW.PEDIDOS AS p
    LEFT JOIN CLIENTES_DEDUP AS c
        ON p.DOCUMENTO:id_cliente::NUMBER(38,0) = c.ID_CLIENTE
    WHERE p.ARCHIVO_ORIGEN ILIKE '%pedidos_1.json%'
      AND COALESCE(ARRAY_SIZE(p.DOCUMENTO:items), 0) = 0
) AS SRC
    ON TGT.PEDIDO_ID = SRC.PEDIDO_ID
WHEN MATCHED THEN UPDATE SET
    TGT.FECHA          = SRC.FECHA,
    TGT.ID_CLIENTE     = SRC.ID_CLIENTE,
    TGT.CIUDAD         = SRC.CIUDAD,
    TGT.MOTIVO         = SRC.MOTIVO,
    TGT.ARCHIVO_ORIGEN = SRC.ARCHIVO_ORIGEN,
    TGT.FECHA_CARGA    = SRC.FECHA_CARGA
WHEN NOT MATCHED THEN INSERT (
    PEDIDO_ID, FECHA, ID_CLIENTE, CIUDAD, MOTIVO, ARCHIVO_ORIGEN, FECHA_CARGA
) VALUES (
    SRC.PEDIDO_ID, SRC.FECHA, SRC.ID_CLIENTE, SRC.CIUDAD, SRC.MOTIVO, SRC.ARCHIVO_ORIGEN, SRC.FECHA_CARGA
);

-- ---------------------------------------------------------------------
-- 5. Verification Queries (Read-Only)
-- ---------------------------------------------------------------------
SELECT
    DOCUMENTO:pedido_id::NUMBER(38,0) AS PEDIDO_ID,
    ARCHIVO_ORIGEN,
    FECHA_CARGA,
    DOCUMENTO
FROM CAFE_ANDINO.RAW.PEDIDOS
ORDER BY PEDIDO_ID;

SELECT
    PEDIDO_ID, FECHA, ID_CLIENTE, CIUDAD, PRODUCTO, CANTIDAD, PRECIO, TOTAL_LINEA
FROM CAFE_ANDINO.STAGE.PEDIDOS_DETALLE
ORDER BY PEDIDO_ID, PRODUCTO;

SELECT
    PEDIDO_ID, FECHA, ID_CLIENTE, CIUDAD, MOTIVO, ARCHIVO_ORIGEN, FECHA_CARGA
FROM CAFE_ANDINO.STAGE.PEDIDOS_SIN_ITEMS
ORDER BY PEDIDO_ID;
