-- ============================================================================
-- Enable MariaDB Persistent Engine-Independent Statistics
-- ============================================================================

USE test;

ANALYZE TABLE sbtest1 PERSISTENT FOR ALL;

SET SESSION use_stat_tables='PREFERABLY';

SELECT @@global.use_stat_tables  AS global_use_stat_tables,
       @@session.use_stat_tables AS session_use_stat_tables;