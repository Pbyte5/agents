-- =====================================================================
-- Script 4: Continuous Ingestion with Snowpipe (pedidos_2.json)
-- Project: Café Andino
-- Author: SQL Engineer Agent
-- Description: Configures Snowpipe for automated ingestion and tests with pedidos_2.json.
-- Governance Notice: Review before executing. Human verification required.
-- =====================================================================

USE WAREHOUSE AGENTTEST;
USE DATABASE CAFE_ANDINO;
USE SCHEMA RAW;

-- 1. Create Snowpipe for Continuous JSON Ingestion
-- Note: AUTO_INGEST is set to FALSE for internal stage manual notification/testing.
-- For cloud storage (S3/GCS/Azure), set AUTO_INGEST = TRUE with SQN/Event notifications.
CREATE OR REPLACE PIPE CAFE_ANDINO.RAW.PIPE_PEDIDOS_ONLINE
    AUTO_INGEST = FALSE
    COMMENT = 'Snowpipe for continuous loading of online orders from stage'
AS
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
    FROM @CAFE_ANDINO.RAW.STAGE_PEDIDOS
)
FILE_FORMAT = (FORMAT_NAME = CAFE_ANDINO.RAW.JSON_FORMAT_PEDIDOS)
ON_ERROR = 'CONTINUE';

-- 2. Pipe Status Verification
SELECT SYSTEM$PIPE_STATUS('CAFE_ANDINO.RAW.PIPE_PEDIDOS_ONLINE') AS ESTADO_PIPE;

-- 3. Ingestion Test with pedidos_2.json
-- Step A: (Human Action) Upload pedidos_2.json to @STAGE_PEDIDOS:
-- PUT file:///path/to/data/pedidos_2.json @CAFE_ANDINO.RAW.STAGE_PEDIDOS AUTO_COMPRESS=TRUE;

-- Step B: Trigger Snowpipe refresh to ingest new files placed on the internal stage
ALTER PIPE CAFE_ANDINO.RAW.PIPE_PEDIDOS_ONLINE REFRESH;

-- 4. Monitor Snowpipe Copy History (Last 2 hours)
SELECT
    FILE_NAME,
    STAGE_LOCATION,
    STATUS,
    ROW_COUNT,
    ROW_PARSED,
    ERROR_COUNT,
    FIRST_ERROR_MESSAGE,
    LAST_LOAD_TIME
FROM TABLE(INFORMATION_SCHEMA.COPY_HISTORY(
    TABLE_NAME => 'CAFE_ANDINO.RAW.PEDIDOS_RAW',
    START_TIME => DATEADD('HOUR', -2, CURRENT_TIMESTAMP())
))
ORDER BY LAST_LOAD_TIME DESC;
