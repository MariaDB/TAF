-- ============================================================================
-- MariaDB InnoDB Persistent Statistics
--
-- Purpose:
--     Capture current InnoDB table and index statistics for comparison between
--     database versions, builds, or commits.
--
--     This script is read-only. It does not collect, update, or flush
--     statistics.
-- ============================================================================

-- ============================================================================
-- InnoDB Table Statistics
-- ============================================================================

SELECT
    database_name,
    table_name,
    last_update,
    n_rows,
    clustered_index_size,
    sum_of_other_index_sizes
FROM mysql.innodb_table_stats
ORDER BY
    database_name,
    table_name;

-- ============================================================================
-- InnoDB Index Statistics
-- ============================================================================

SELECT
    database_name,
    table_name,
    index_name,
    last_update,
    stat_name,
    stat_value,
    sample_size,
    stat_description
FROM mysql.innodb_index_stats
ORDER BY
    database_name,
    table_name,
    index_name,
    stat_name;      