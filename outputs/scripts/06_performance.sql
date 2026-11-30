-- =====================================================================
-- 06_performance.sql — Part 5: 5M-Row Benchmarks, Caching & Cost Control
-- Project: Café Andino (Account Objects: WH_QUERY, WH_LOAD)
-- Reorganizes: bad/Analytics.sql (exact SQL preserved; duplicated June
--              query & CLUSTER BY block removed)
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Generate 5,000,000 synthetic rows in ANALYTICS.VENTAS_HISTORICO
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE CAFE_ANDINO.ANALYTICS.VENTAS_HISTORICO AS
WITH BASE AS (
    SELECT
        (SEQ8() + 1)::NUMBER(38,0)             AS ID_VENTA,
        DATEADD(
            'DAY',
            UNIFORM(0, 698, RANDOM()),
            '2025-01-01'::DATE
        )                                      AS FECHA,
        UNIFORM(1, 3, RANDOM())                AS TIENDA_IDX,
        UNIFORM(1, 3, RANDOM())                AS PRODUCTO_IDX,
        UNIFORM(1, 10, RANDOM())::NUMBER(38,0) AS CANTIDAD
    FROM TABLE(GENERATOR(ROWCOUNT => 5000000))
)
SELECT
    ID_VENTA,
    FECHA,
    CASE TIENDA_IDX
        WHEN 1 THEN 'Bogotá'
        WHEN 2 THEN 'Medellín'
        ELSE 'Cali'
    END::VARCHAR(50)                           AS TIENDA,
    CASE PRODUCTO_IDX
        WHEN 1 THEN 'Café americano'
        WHEN 2 THEN 'Capuchino'
        ELSE 'Croissant'
    END::VARCHAR(100)                          AS PRODUCTO,
    CANTIDAD,
    CASE PRODUCTO_IDX
        WHEN 1 THEN 6500.00
        WHEN 2 THEN 9000.00
        ELSE 8000.00
    END::NUMBER(12,2)                          AS PRECIO_UNIT
FROM BASE;

-- Validation counts
SELECT
    COUNT(*)   AS TOTAL_FILAS,
    MIN(FECHA) AS FECHA_MIN,
    MAX(FECHA) AS FECHA_MAX
FROM CAFE_ANDINO.ANALYTICS.VENTAS_HISTORICO;

SELECT
    PRODUCTO,
    PRECIO_UNIT,
    COUNT(*) AS FILAS
FROM CAFE_ANDINO.ANALYTICS.VENTAS_HISTORICO
GROUP BY PRODUCTO, PRECIO_UNIT
ORDER BY PRODUCTO;

-- ---------------------------------------------------------------------
-- 2. Cache Behavior & Warehouse Sizing Benchmark (2026 Monthly Revenue)
-- ---------------------------------------------------------------------
-- Governance Gate (Human Authorization Required for ALTER WAREHOUSE):
-- ALTER WAREHOUSE WH_QUERY SUSPEND;
-- ALTER WAREHOUSE WH_QUERY RESUME;
-- ALTER WAREHOUSE WH_QUERY SET WAREHOUSE_SIZE = 'XSMALL';

SELECT
    DATE_TRUNC('MONTH', FECHA)  AS MES,
    TIENDA,
    SUM(CANTIDAD * PRECIO_UNIT) AS INGRESOS
FROM CAFE_ANDINO.ANALYTICS.VENTAS_HISTORICO
WHERE FECHA >= '2026-01-01'::DATE
  AND FECHA <  '2027-01-01'::DATE
GROUP BY
    DATE_TRUNC('MONTH', FECHA),
    TIENDA
ORDER BY
    MES,
    TIENDA;

-- ---------------------------------------------------------------------
-- 3. Micro-Partition Pruning & CLUSTER BY (FECHA)
-- ---------------------------------------------------------------------
SELECT
    TIENDA,
    PRODUCTO,
    SUM(CANTIDAD)               AS UNIDADES,
    SUM(CANTIDAD * PRECIO_UNIT) AS INGRESOS
FROM CAFE_ANDINO.ANALYTICS.VENTAS_HISTORICO
WHERE FECHA >= '2026-06-01'::DATE
  AND FECHA <= '2026-06-30'::DATE
GROUP BY
    TIENDA,
    PRODUCTO
ORDER BY
    TIENDA,
    PRODUCTO;

SELECT SYSTEM$CLUSTERING_INFORMATION('CAFE_ANDINO.ANALYTICS.VENTAS_HISTORICO', '(FECHA)') AS CLUSTERING_ANTES;

-- Governance Gate (Human Authorization Required):
-- ALTER TABLE CAFE_ANDINO.ANALYTICS.VENTAS_HISTORICO CLUSTER BY (FECHA);

SELECT SYSTEM$CLUSTERING_INFORMATION('CAFE_ANDINO.ANALYTICS.VENTAS_HISTORICO', '(FECHA)') AS CLUSTERING_DESPUES;

-- ---------------------------------------------------------------------
-- 4. Slowest Queries Audit (INFORMATION_SCHEMA.QUERY_HISTORY)
-- ---------------------------------------------------------------------
SELECT
    QUERY_ID,
    WAREHOUSE_NAME,
    WAREHOUSE_SIZE,
    EXECUTION_STATUS,
    TOTAL_ELAPSED_TIME / 1000.0 AS ELAPSED_SECONDS,
    BYTES_SCANNED,
    ROWS_PRODUCED,
    START_TIME,
    LEFT(QUERY_TEXT, 200)       AS QUERY_PREVIEW
FROM TABLE(CAFE_ANDINO.INFORMATION_SCHEMA.QUERY_HISTORY(
    END_TIME_RANGE_START => DATEADD('DAY', -6, CURRENT_TIMESTAMP()),
    RESULT_LIMIT         => 100
))
WHERE EXECUTION_STATUS = 'SUCCESS'
  AND WAREHOUSE_NAME IS NOT NULL
ORDER BY TOTAL_ELAPSED_TIME DESC
LIMIT 10;
