-- =====================================================================
-- Script 1: Snowflake Environment Setup
-- Project: Café Andino
-- Author: SQL Engineer Agent
-- Description: Creates Warehouse, Database, Schemas, Roles, and Grants.
-- Governance Notice: Review before executing in Snowflake with ACCOUNTADMIN/SYSADMIN.
-- =====================================================================

-- 1. Create Virtual Warehouse with auto-suspend and auto-resume for cost control
CREATE WAREHOUSE IF NOT EXISTS AGENTTEST
    WITH
    WAREHOUSE_SIZE = 'XSMALL'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = TRUE
    COMMENT = 'Virtual Warehouse for Café Andino analytics and agent operations';

-- 2. Create Project Database
CREATE DATABASE IF NOT EXISTS CAFE_ANDINO
    COMMENT = 'Core database for Café Andino sales and online orders';

-- 3. Create Schemas
CREATE SCHEMA IF NOT EXISTS CAFE_ANDINO.RAW
    COMMENT = 'Landing zone for raw store CSV data and online JSON orders';

CREATE SCHEMA IF NOT EXISTS CAFE_ANDINO.ANALYTICS
    COMMENT = 'Business marts and reporting views';

-- 4. Role-Based Access Control (RBAC) Setup for Agent
CREATE ROLE IF NOT EXISTS ROLE_AGENT_READ
    COMMENT = 'Read-only role assigned to automated agents and analysts';

-- 5. Grant Usage and Privileges to Read-Only Role
GRANT USAGE ON WAREHOUSE AGENTTEST TO ROLE ROLE_AGENT_READ;
GRANT USAGE ON DATABASE CAFE_ANDINO TO ROLE ROLE_AGENT_READ;
GRANT USAGE ON SCHEMA CAFE_ANDINO.RAW TO ROLE ROLE_AGENT_READ;
GRANT USAGE ON SCHEMA CAFE_ANDINO.ANALYTICS TO ROLE ROLE_AGENT_READ;

-- Grant SELECT on current and future tables/views in RAW & ANALYTICS
GRANT SELECT ON ALL TABLES IN SCHEMA CAFE_ANDINO.RAW TO ROLE ROLE_AGENT_READ;
GRANT SELECT ON FUTURE TABLES IN SCHEMA CAFE_ANDINO.RAW TO ROLE ROLE_AGENT_READ;
GRANT SELECT ON ALL VIEWS IN SCHEMA CAFE_ANDINO.RAW TO ROLE ROLE_AGENT_READ;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA CAFE_ANDINO.RAW TO ROLE ROLE_AGENT_READ;

GRANT SELECT ON ALL TABLES IN SCHEMA CAFE_ANDINO.ANALYTICS TO ROLE ROLE_AGENT_READ;
GRANT SELECT ON FUTURE TABLES IN SCHEMA CAFE_ANDINO.ANALYTICS TO ROLE ROLE_AGENT_READ;
GRANT SELECT ON ALL VIEWS IN SCHEMA CAFE_ANDINO.ANALYTICS TO ROLE ROLE_AGENT_READ;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA CAFE_ANDINO.ANALYTICS TO ROLE ROLE_AGENT_READ;

-- 6. Assign Role to User AGENT_IA
GRANT ROLE ROLE_AGENT_READ TO USER AGENT_IA;
