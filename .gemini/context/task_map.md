Tasks MAP: Effort, Impact y Delegation
| Task | Effort | Impact | Responsible | Reason |
| :--- | :--- | :--- | :--- | :--- |
| Configure Warehouse, DB y Role in Snowflake | Low | Hight | Human | Cost control and first permissions. |
| Write DDL, File Formats y COPY INTO | Medium | High | Agent (sql_engineer) + Human verification | Accelerated Syntax, but it needs validate data types. |
| Decide before corrupted rows (id_venta=7) | Low | High | Human | Bussiness decision/data quality (Discard vs. Fix). |
| Write query wtih LATERAL FLATTEN and SNOWPIPE | Medium | High | Agent (sql_engineer) + Human Verification | Standard pattern in Snowflake; human verifies JSON path. |
| Upload files (PUT/Snowsight) and execute scripts| Low | High | Human | Agents do not have write/execute permissions in Snowflake. |
| DDcument tables, workflow, and update status | Medium | Medum | Agent (doc_writer) | TRepetitive task ideal to delegate after verifying scripts. |
| Draft executive summary of queries | Low | High | Agent(data_analyst) + Human verification| HHuman cross-checks figures against Snowsight before delivery. |