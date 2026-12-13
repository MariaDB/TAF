-- ============================================================================
-- MariaDB Schema Index Definitions and Statistics
-- ============================================================================

SELECT
    table_schema,
    table_name,
    index_name,
    non_unique,
    seq_in_index,
    column_name,
    collation,
    cardinality,
    sub_part,
    nullable,
    index_type
FROM information_schema.statistics
WHERE table_schema NOT IN (
    'information_schema',
    'performance_schema',
    'mysql',
    'sys'
)
ORDER BY
    table_schema,
    table_name,
    index_name,
    seq_in_index;