-- ============================================================================
-- MariaDB Schema Column Definitions
-- ============================================================================

SELECT
    table_schema,
    table_name,
    ordinal_position,
    column_name,
    column_type,
    is_nullable,
    column_default,
    character_set_name,
    collation_name,
    column_key,
    extra
FROM information_schema.columns
WHERE table_schema NOT IN (
    'information_schema',
    'performance_schema',
    'mysql',
    'sys'
)
ORDER BY
    table_schema,
    table_name,
    ordinal_position;