-- =====================================================================
-- 02_csv_ingestion.sql — Part 2: Batch CSV Tables, Stages & Idempotent Loads
-- Project: Café Andino (Account Objects: WH_LOAD, FF_CSV_CAFE_ANDINO)
-- Consolidates:
--   bad/setting_up.sql (RAW.VENTAS, RAW.CLIENTES)
--   bad/file_format-stage.sql (FF_CSV_CAFE_ANDINO, STAGE_VENTAS, STAGE_CLIENTES)
--   bad/ingestion.sql (ventas_1..3.csv, duplicate COPY INTO removed)
--   bad/upload.sql (clientes.csv load)
--   bad/proof_queries.sql (RAW.VENTAS duplicate audit)
-- Governance: Human review required before executing in Snowflake.
-- =====================================================================

USE WAREHOUSE WH_LOAD;
USE DATABASE CAFE_ANDINO;
USE SCHEMA RAW;

-- ---------------------------------------------------------------------
-- 1. Raw landing tables with source & load audit columns
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS CAFE_ANDINO.RAW.VENTAS (
    ID_VENTA        NUMBER(38,0)   COMMENT 'Unique sale identifier',
    FECHA           DATE           COMMENT 'Sale date (YYYY-MM-DD)',
    TIENDA          VARCHAR(100)   COMMENT 'Physical store city',
    PRODUCTO        VARCHAR(100)   COMMENT 'Product name',
    CANTIDAD        NUMBER(38,0)   COMMENT 'Units sold',
    PRECIO_UNIT     NUMBER(12,2)   COMMENT 'Unit price in COP',
    ARCHIVO_ORIGEN  VARCHAR(255)   COMMENT 'Source filename via METADATA$FILENAME',
    FECHA_CARGA     TIMESTAMP_NTZ  DEFAULT CURRENT_TIMESTAMP() COMMENT 'Load timestamp'
);

CREATE TABLE IF NOT EXISTS CAFE_ANDINO.RAW.CLIENTES (
    ID_CLIENTE      NUMBER(38,0)   COMMENT 'Unique customer identifier',
    NOMBRE          VARCHAR(150)   COMMENT 'Customer full name',
    CORREO          VARCHAR(255)   COMMENT 'Customer email address (PII)',
    CIUDAD          VARCHAR(100)   COMMENT 'Customer city',
    NIVEL           VARCHAR(50)    COMMENT 'Loyalty tier (oro, plata, bronce)',
    ARCHIVO_ORIGEN  VARCHAR(255)   COMMENT 'Source filename via METADATA$FILENAME',
    FECHA_CARGA     TIMESTAMP_NTZ  DEFAULT CURRENT_TIMESTAMP() COMMENT 'Load timestamp'
);

-- ---------------------------------------------------------------------
-- 2. Shared CSV File Format & Separate Internal Stages
--    (Exact definition from bad/file_format-stage.sql)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FILE FORMAT CAFE_ANDINO.RAW.FF_CSV_CAFE_ANDINO
    TYPE                         = 'CSV'
    FIELD_DELIMITER              = ','
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    TRIM_SPACE                   = TRUE
    NULL_IF                      = ('NULL', 'null', '');

CREATE STAGE IF NOT EXISTS CAFE_ANDINO.RAW.STAGE_VENTAS
    FILE_FORMAT = CAFE_ANDINO.RAW.FF_CSV_CAFE_ANDINO
    COMMENT     = 'Internal stage for sales data in csv format';

CREATE STAGE IF NOT EXISTS CAFE_ANDINO.RAW.STAGE_CLIENTES
    FILE_FORMAT = CAFE_ANDINO.RAW.FF_CSV_CAFE_ANDINO
    COMMENT     = 'Internal stage for clients data in csv format';

LIST @CAFE_ANDINO.RAW.STAGE_VENTAS;
LIST @CAFE_ANDINO.RAW.STAGE_CLIENTES;

-- ---------------------------------------------------------------------
-- 3. Validate ventas_1.csv before loading (expects row 7 cantidad='dos' error)
-- ---------------------------------------------------------------------
COPY INTO CAFE_ANDINO.RAW.VENTAS
    FROM @CAFE_ANDINO.RAW.STAGE_VENTAS
    FILE_FORMAT     = (FORMAT_NAME = 'CAFE_ANDINO.RAW.FF_CSV_CAFE_ANDINO')
    PATTERN         = '.*ventas_1\\.csv(\\.gz)?$'
    VALIDATION_MODE = 'RETURN_ERRORS';

-- ---------------------------------------------------------------------
-- 4. Load valid rows of ventas_1.csv (ON_ERROR = 'CONTINUE')
-- ---------------------------------------------------------------------
COPY INTO CAFE_ANDINO.RAW.VENTAS (
    ID_VENTA,
    FECHA,
    TIENDA,
    PRODUCTO,
    CANTIDAD,
    PRECIO_UNIT,
    ARCHIVO_ORIGEN,
    FECHA_CARGA
)
FROM (
    SELECT
        $1::NUMBER(38,0),
        $2::DATE,
        $3::VARCHAR(100),
        $4::VARCHAR(100),
        $5::NUMBER(38,0),
        $6::NUMBER(12,2),
        METADATA$FILENAME,
        CURRENT_TIMESTAMP()::TIMESTAMP_NTZ
    FROM @CAFE_ANDINO.RAW.STAGE_VENTAS
)
FILE_FORMAT = (FORMAT_NAME = 'CAFE_ANDINO.RAW.FF_CSV_CAFE_ANDINO')
PATTERN     = '.*ventas_1\\.csv(\\.gz)?$'
ON_ERROR    = 'CONTINUE';

-- ---------------------------------------------------------------------
-- 5. Idempotent MERGE for ventas_2.csv
--    - Deduplicates id_venta = 8
--    - Inserts corrected id_venta = 7 (cantidad = 2)
--    - Normalizes mixed DD/MM/YYYY date on id_venta = 11 -> 2026-11-05
-- ---------------------------------------------------------------------
MERGE INTO CAFE_ANDINO.RAW.VENTAS AS TGT
USING (
    SELECT
        TRY_TO_NUMBER(TRIM($1))::NUMBER(38,0) AS ID_VENTA,
        COALESCE(
            TRY_TO_DATE(TRIM($2), 'YYYY-MM-DD'),
            TRY_TO_DATE(TRIM($2), 'DD/MM/YYYY')
        )                                     AS FECHA,
        TRIM($3)::VARCHAR(100)                AS TIENDA,
        TRIM($4)::VARCHAR(100)                AS PRODUCTO,
        TRY_TO_NUMBER(TRIM($5))::NUMBER(38,0) AS CANTIDAD,
        TRY_TO_DECIMAL(TRIM($6), 12, 2)       AS PRECIO_UNIT,
        METADATA$FILENAME                     AS ARCHIVO_ORIGEN,
        CURRENT_TIMESTAMP()::TIMESTAMP_NTZ    AS FECHA_CARGA
    FROM @CAFE_ANDINO.RAW.STAGE_VENTAS
        (FILE_FORMAT => 'CAFE_ANDINO.RAW.FF_CSV_CAFE_ANDINO', PATTERN => '.*ventas_2\\.csv(\\.gz)?$')
    WHERE TRY_TO_NUMBER(TRIM($1)) IS NOT NULL
      AND TRY_TO_NUMBER(TRIM($5)) IS NOT NULL
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY TRY_TO_NUMBER(TRIM($1))
        ORDER BY METADATA$FILE_ROW_NUMBER DESC
    ) = 1
) AS SRC
    ON TGT.ID_VENTA = SRC.ID_VENTA
WHEN NOT MATCHED THEN INSERT (
    ID_VENTA, FECHA, TIENDA, PRODUCTO, CANTIDAD, PRECIO_UNIT, ARCHIVO_ORIGEN, FECHA_CARGA
) VALUES (
    SRC.ID_VENTA, SRC.FECHA, SRC.TIENDA, SRC.PRODUCTO, SRC.CANTIDAD, SRC.PRECIO_UNIT, SRC.ARCHIVO_ORIGEN, SRC.FECHA_CARGA
);

-- ---------------------------------------------------------------------
-- 6. Idempotent MERGE for ventas_3.csv (enriches missing precio_unit)
-- ---------------------------------------------------------------------
MERGE INTO CAFE_ANDINO.RAW.VENTAS AS TGT
USING (
    WITH PRECIOS_POR_PRODUCTO AS (
        SELECT
            PRODUCTO,
            PRECIO_UNIT
        FROM CAFE_ANDINO.RAW.VENTAS
        WHERE PRECIO_UNIT IS NOT NULL
        QUALIFY ROW_NUMBER() OVER (
            PARTITION BY PRODUCTO
            ORDER BY FECHA DESC, FECHA_CARGA DESC
        ) = 1
    )
    SELECT
        TRY_TO_NUMBER(TRIM(s.$1))::NUMBER(38,0) AS ID_VENTA,
        COALESCE(
            TRY_TO_DATE(TRIM(s.$2), 'YYYY-MM-DD'),
            TRY_TO_DATE(TRIM(s.$2), 'DD/MM/YYYY')
        )                                       AS FECHA,
        TRIM(s.$3)::VARCHAR(100)                AS TIENDA,
        TRIM(s.$4)::VARCHAR(100)                AS PRODUCTO,
        TRY_TO_NUMBER(TRIM(s.$5))::NUMBER(38,0) AS CANTIDAD,
        p.PRECIO_UNIT                           AS PRECIO_UNIT,
        METADATA$FILENAME                       AS ARCHIVO_ORIGEN,
        CURRENT_TIMESTAMP()::TIMESTAMP_NTZ      AS FECHA_CARGA
    FROM @CAFE_ANDINO.RAW.STAGE_VENTAS
        (FILE_FORMAT => 'CAFE_ANDINO.RAW.FF_CSV_CAFE_ANDINO', PATTERN => '.*ventas_3\\.csv(\\.gz)?$') AS s
    LEFT JOIN PRECIOS_POR_PRODUCTO AS p
        ON LOWER(TRIM(s.$4)) = LOWER(TRIM(p.PRODUCTO))
    WHERE TRY_TO_NUMBER(TRIM(s.$1)) IS NOT NULL
      AND TRY_TO_NUMBER(TRIM(s.$5)) IS NOT NULL
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY TRY_TO_NUMBER(TRIM(s.$1))
        ORDER BY METADATA$FILE_ROW_NUMBER DESC
    ) = 1
) AS SRC
    ON TGT.ID_VENTA = SRC.ID_VENTA
WHEN NOT MATCHED THEN INSERT (
    ID_VENTA, FECHA, TIENDA, PRODUCTO, CANTIDAD, PRECIO_UNIT, ARCHIVO_ORIGEN, FECHA_CARGA
) VALUES (
    SRC.ID_VENTA, SRC.FECHA, SRC.TIENDA, SRC.PRODUCTO, SRC.CANTIDAD, SRC.PRECIO_UNIT, SRC.ARCHIVO_ORIGEN, SRC.FECHA_CARGA
);

-- ---------------------------------------------------------------------
-- 7. Load clientes.csv into RAW.CLIENTES
-- ---------------------------------------------------------------------
COPY INTO CAFE_ANDINO.RAW.CLIENTES (
    ID_CLIENTE,
    NOMBRE,
    CORREO,
    CIUDAD,
    NIVEL,
    ARCHIVO_ORIGEN,
    FECHA_CARGA
)
FROM (
    SELECT
        $1::NUMBER(38,0),
        $2::VARCHAR(150),
        $3::VARCHAR(255),
        $4::VARCHAR(100),
        $5::VARCHAR(50),
        METADATA$FILENAME,
        CURRENT_TIMESTAMP()::TIMESTAMP_NTZ
    FROM @CAFE_ANDINO.RAW.STAGE_CLIENTES
)
FILE_FORMAT = (FORMAT_NAME = 'CAFE_ANDINO.RAW.FF_CSV_CAFE_ANDINO', SKIP_HEADER = 1)
PATTERN     = '.*clientes\\.csv(\\.gz)?$'
ON_ERROR    = 'ABORT_STATEMENT';

-- ---------------------------------------------------------------------
-- 8. Proof Queries: Zero Duplicates & Full Row Verification (Read-Only)
-- ---------------------------------------------------------------------
SELECT
    COUNT(*)                 AS TOTAL_FILAS,
    COUNT(DISTINCT ID_VENTA) AS IDS_VENTA_UNICOS
FROM CAFE_ANDINO.RAW.VENTAS;

SELECT
    ID_VENTA,
    COUNT(*) AS VECES_CARGADO
FROM CAFE_ANDINO.RAW.VENTAS
GROUP BY ID_VENTA
HAVING COUNT(*) > 1;

SELECT
    ID_VENTA, FECHA, TIENDA, PRODUCTO, CANTIDAD, PRECIO_UNIT, ARCHIVO_ORIGEN, FECHA_CARGA
FROM CAFE_ANDINO.RAW.VENTAS
ORDER BY ID_VENTA;

SELECT
    ID_CLIENTE, NOMBRE, CORREO, CIUDAD, NIVEL, ARCHIVO_ORIGEN, FECHA_CARGA
FROM CAFE_ANDINO.RAW.CLIENTES
ORDER BY ID_CLIENTE;
