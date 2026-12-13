-- ============================================================================
-- MariaDB MDEV Performance Snapshot Full
-- ============================================================================

SELECT '=== GLOBAL STATUS ===' AS section;
\. scripts/sql/mariadb/status/global_status_core.sql

SELECT '=== GLOBAL VARIABLES ===' AS section;
\. scripts/sql/mariadb/status/global_variables_dump.sql

SELECT '=== ENGINE-INDEPENDENT STATISTICS ===' AS section;
\. scripts/sql/mariadb/statistics/engine_independent_statistics.sql

SELECT '=== INNODB STATISTICS ===' AS section;
\. scripts/sql/mariadb/statistics/innodb_statistics.sql

SELECT '=== SESSION PERFORMANCE STATUS ===' AS section;
\. scripts/sql/mariadb/status/session_status_performance.sql

SELECT '=== CHARACTER SET / COLLATION ===' AS section;
\. scripts/sql/mariadb/character_sets/character_set_collation.sql

SELECT '=== SCHEMA COLUMNS ===' AS section;
\. scripts/sql/mariadb/storage/schema_columns.sql

SELECT '=== SCHEMA INDEXES ===' AS section;
\. scripts/sql/mariadb/storage/schema_indexes.sql

SELECT '=== STORAGE SIZES ===' AS section;
\. scripts/sql/mariadb/storage/storage_sizes.sql

SELECT '=== PERFORMANCE SCHEMA DIGEST CPU ===' AS section;
\. scripts/sql/mariadb/performance_schema/digest_cpu_cost.sql

SELECT '=== PERFORMANCE SCHEMA STATEMENTS ===' AS section;
\. scripts/sql/mariadb/performance_schema/digest_statements_top20.sql

SELECT '=== PERFORMANCE SCHEMA FILE IO ===' AS section;
\. scripts/sql/mariadb/performance_schema/file_io_top20.sql

SELECT '=== PERFORMANCE SCHEMA TABLE IO ===' AS section;
\. scripts/sql/mariadb/performance_schema/table_io_top20.sql

SELECT '=== PERFORMANCE SCHEMA WAITS ===' AS section;
\. scripts/sql/mariadb/performance_schema/global_waits_top30.sql

SELECT '=== PERFORMANCE SCHEMA METADATA LOCKS ===' AS section;
\. scripts/sql/mariadb/performance_schema/metadata_locks.sql

SELECT '=== PERFORMANCE SCHEMA GLOBAL STAGES ===' AS section;
\. scripts/sql/mariadb/performance_schema/global_stages_top30.sql

SELECT '=== MDEV PERFORMANCE SNAPSHOT FULL COMPLETE ===' AS section;