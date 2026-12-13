-- ============================================================================
-- MariaDB SQL Collector Smoke Test
--
-- Purpose:
--     Execute every generic MariaDB SQL collector to validate that each file
--     runs successfully against the active MariaDB server.
--
-- Excluded:
--     explain/explain_sbtest1_range_suite.sql
--         Workload-specific sbtest1 queries.
--
--     performance_schema/table_io_waits_test_schema.sql
--         Explicitly limited to the 'test' schema.
--
--     mdev/mdev_performance_snapshot.sql
--     mdev/mdev_performance_snapshot_full.sql
--         Aggregators of collectors already executed below.
-- ============================================================================

SELECT '=== CHARACTER SET / COLLATION ===' AS section;
\. scripts/sql/mariadb/character_sets/character_set_collation.sql

SELECT '=== DATABASE SIZE ===' AS section;
\. scripts/sql/database_size.sql

SELECT '=== INNODB CORE METRICS ===' AS section;
\. scripts/sql/mariadb/innodb/innodb_core_metrics.sql

SELECT '=== ENGINE-INDEPENDENT STATISTICS ===' AS section;
\. scripts/sql/mariadb/statistics/engine_independent_statistics.sql

SELECT '=== INNODB STATISTICS ===' AS section;
\. scripts/sql/mariadb/statistics/innodb_statistics.sql

SELECT '=== GLOBAL STATUS ===' AS section;
\. scripts/sql/mariadb/status/global_status_core.sql

SELECT '=== GLOBAL VARIABLES ===' AS section;
\. scripts/sql/mariadb/status/global_variables_dump.sql

SELECT '=== SESSION PERFORMANCE STATUS ===' AS section;
\. scripts/sql/mariadb/status/session_status_performance.sql

SELECT '=== SCHEMA COLUMNS ===' AS section;
\. scripts/sql/mariadb/storage/schema_columns.sql

SELECT '=== SCHEMA INDEXES ===' AS section;
\. scripts/sql/mariadb/storage/schema_indexes.sql

SELECT '=== STORAGE SIZES ===' AS section;
\. scripts/sql/mariadb/storage/storage_sizes.sql

SELECT '=== PERFORMANCE SCHEMA DIGEST CPU COST ===' AS section;
\. scripts/sql/mariadb/performance_schema/digest_cpu_cost.sql

SELECT '=== PERFORMANCE SCHEMA DIGEST STATEMENTS TOP 20 ===' AS section;
\. scripts/sql/mariadb/performance_schema/digest_statements_top20.sql

SELECT '=== PERFORMANCE SCHEMA FILE IO TOP 20 ===' AS section;
\. scripts/sql/mariadb/performance_schema/file_io_top20.sql

SELECT '=== PERFORMANCE SCHEMA GLOBAL STAGES FULL ===' AS section;
\. scripts/sql/mariadb/performance_schema/global_stages_full.sql

SELECT '=== PERFORMANCE SCHEMA GLOBAL STAGES TOP 30 ===' AS section;
\. scripts/sql/mariadb/performance_schema/global_stages_top30.sql

SELECT '=== PERFORMANCE SCHEMA GLOBAL WAITS FULL ===' AS section;
\. scripts/sql/mariadb/performance_schema/global_waits_full.sql

SELECT '=== PERFORMANCE SCHEMA GLOBAL WAITS TOP 30 ===' AS section;
\. scripts/sql/mariadb/performance_schema/global_waits_top30.sql

SELECT '=== PERFORMANCE SCHEMA METADATA LOCKS ===' AS section;
\. scripts/sql/mariadb/performance_schema/metadata_locks.sql

SELECT '=== PERFORMANCE SCHEMA TABLE IO TOP 20 ===' AS section;
\. scripts/sql/mariadb/performance_schema/table_io_top20.sql

SELECT '=== ALL GENERIC MARIADB SQL COLLECTORS COMPLETE ===' AS section;