-- ============================================================================
-- MariaDB Engine-Independent Statistics
-- ============================================================================

SELECT @@global.use_stat_tables  AS global_use_stat_tables,
       @@session.use_stat_tables AS session_use_stat_tables;

SELECT
    db_name,
    table_name,
    cardinality
FROM mysql.table_stats
ORDER BY db_name, table_name;

SELECT
    db_name,
    table_name,
    index_name,
    prefix_arity,
    avg_frequency
FROM mysql.index_stats
ORDER BY db_name, table_name, index_name, prefix_arity;

SELECT
    db_name,
    table_name,
    column_name,
    min_value,
    max_value,
    nulls_ratio,
    avg_length,
    avg_frequency,
    hist_size,
    hist_type
FROM mysql.column_stats
ORDER BY db_name, table_name, column_name;