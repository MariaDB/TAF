-- ============================================================================
-- MariaDB MDEV Performance Snapshot
-- ============================================================================

SELECT '=== GLOBAL STATUS ===' AS section;
\. scripts/sql/mariadb/status/global_status_core.sql

SELECT '=== GLOBAL VARIABLES ===' AS section;
\. scripts/sql/mariadb/status/global_variables_dump.sql

SELECT '=== ENGINE-INDEPENDENT STATISTICS ===' AS section;
\. scripts/sql/mariadb/statistics/engine_independent_statistics.sql

SELECT '=== INNODB STATISTICS ===' AS section;
\. scripts/sql/mariadb/statistics/innodb_statistics.sql

SELECT '=== STORAGE SIZES ===' AS section;
\. scripts/sql/mariadb/storage/storage_sizes.sql

SELECT '=== SESSION PERFORMANCE STATUS ===' AS section;
\. scripts/sql/mariadb/status/session_status_performance.sql

SELECT '=== CHARACTER SET / COLLATION ===' AS section;
\. scripts/sql/mariadb/character_sets/character_set_collation.sql

SELECT '=== SCHEMA COLUMNS ===' AS section;
\. scripts/sql/mariadb/storage/schema_columns.sql

SELECT '=== SCHEMA INDEXES ===' AS section;
\. scripts/sql/mariadb/storage/schema_indexes.sql

SELECT '=== MDEV PERFORMANCE SNAPSHOT COMPLETE ===' AS section;