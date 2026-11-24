-- =====================================================================
-- Script 5: Business Intelligence & Executive Analytics Queries
-- Project: Café Andino
-- Author: SQL Engineer Agent
-- Description: Analytical queries answering business questions for physical and online channels.
-- Governance Notice: Read-only queries complying with governance rules.
-- =====================================================================

USE WAREHOUSE AGENTTEST;
USE DATABASE CAFE_ANDINO;

-- ---------------------------------------------------------------------
-- Query 1: Net Sales per Physical Store
-- Business Metric: SUM(CANTIDAD * PRECIO_UNITARIO)
-- ---------------------------------------------------------------------
SELECT
    TIENDA                                     AS TIENDA,
    COUNT(DISTINCT ID_VENTA)                   AS TOTAL_TRANSACCIONES,
    SUM(CANTIDAD)                              AS UNIDADES_VENDIDAS,
    SUM(CANTIDAD * PRECIO_UNITARIO)            AS VENTAS_NETAS_COP,
    ROUND(AVG(CANTIDAD * PRECIO_UNITARIO), 2)  AS TICKET_PROMEDIO_COP
FROM CAFE_ANDINO.RAW.VENTAS_TIENDAS
GROUP BY
    TIENDA
ORDER BY
    VENTAS_NETAS_COP DESC;

-- ---------------------------------------------------------------------
-- Query 2: Top Online Product by City
-- Business Metric: Highest quantity sold per city from online channel
-- ---------------------------------------------------------------------
WITH VENTAS_ONLINE_POR_CIUDAD AS (
    SELECT
        CIUDAD,
        PRODUCTO,
        SUM(CANTIDAD)                          AS TOTAL_UNIDADES,
        SUM(TOTAL_LINEA_COP)                   AS TOTAL_INGRESOS_COP,
        ROW_NUMBER() OVER (
            PARTITION BY CIUDAD
            ORDER BY SUM(CANTIDAD) DESC, SUM(TOTAL_LINEA_COP) DESC
        ) AS RANKING_CIUDAD
    FROM CAFE_ANDINO.ANALYTICS.V_PEDIDOS_ONLINE_FLATTENED
    GROUP BY
        CIUDAD,
        PRODUCTO
)
SELECT
    CIUDAD,
    PRODUCTO                                   AS PRODUCTO_MAS_VENDIDO,
    TOTAL_UNIDADES,
    TOTAL_INGRESOS_COP
FROM VENTAS_ONLINE_POR_CIUDAD
WHERE RANKING_CIUDAD = 1
ORDER BY
    TOTAL_INGRESOS_COP DESC;

-- ---------------------------------------------------------------------
-- Query 3: Consolidated Omnichannel Revenue (Physical Stores + Online)
-- ---------------------------------------------------------------------
WITH TOTALES_FISICOS AS (
    SELECT
        'TIENDA FISICA'                        AS CANAL,
        TIENDA                                 AS UBICACION,
        SUM(CANTIDAD * PRECIO_UNITARIO)        AS INGRESOS_TOTALES_COP
    FROM CAFE_ANDINO.RAW.VENTAS_TIENDAS
    GROUP BY
        TIENDA
),
TOTALES_ONLINE AS (
    SELECT
        'ONLINE'                               AS CANAL,
        CIUDAD                                 AS UBICACION,
        SUM(TOTAL_LINEA_COP)                   AS INGRESOS_TOTALES_COP
    FROM CAFE_ANDINO.ANALYTICS.V_PEDIDOS_ONLINE_FLATTENED
    GROUP BY
        CIUDAD
)
SELECT * FROM TOTALES_FISICOS
UNION ALL
SELECT * FROM TOTALES_ONLINE
ORDER BY
    INGRESOS_TOTALES_COP DESC;

-- ---------------------------------------------------------------------
-- Query 4: Best-Selling Products Overall (Volume & Revenue)
-- ---------------------------------------------------------------------
WITH PRODUCTOS_TODOS AS (
    SELECT
        PRODUCTO,
        CANTIDAD,
        (CANTIDAD * PRECIO_UNITARIO)           AS MONTO_TOTAL_COP
    FROM CAFE_ANDINO.RAW.VENTAS_TIENDAS

    UNION ALL

    SELECT
        PRODUCTO,
        CANTIDAD,
        TOTAL_LINEA_COP                        AS MONTO_TOTAL_COP
    FROM CAFE_ANDINO.ANALYTICS.V_PEDIDOS_ONLINE_FLATTENED
)
SELECT
    PRODUCTO,
    SUM(CANTIDAD)                              AS UNIDADES_TOTALES,
    SUM(MONTO_TOTAL_COP)                       AS INGRESOS_TOTALES_COP
FROM PRODUCTOS_TODOS
GROUP BY
    PRODUCTO
ORDER BY
    INGRESOS_TOTALES_COP DESC;
