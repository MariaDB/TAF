-- ============================================================================
-- MariaDB Character Set and Collation
-- ============================================================================

-- Server, database, and connection defaults.
SELECT
    @@character_set_server     AS character_set_server,
    @@collation_server         AS collation_server,
    @@character_set_database   AS character_set_database,
    @@collation_database       AS collation_database,
    @@character_set_client     AS character_set_client,
    @@character_set_connection AS character_set_connection,
    @@collation_connection     AS collation_connection,
    @@character_set_results    AS character_set_results;

-- User schema defaults.
SELECT
    schema_name,
    default_character_set_name,
    default_collation_name
FROM information_schema.schemata
WHERE schema_name NOT IN (
    'information_schema',
    'performance_schema',
    'mysql',
    'sys'
)
ORDER BY schema_name;

-- User table collations.
SELECT
    table_schema,
    table_name,
    table_collation
FROM information_schema.tables
WHERE table_type = 'BASE TABLE'
  AND table_schema NOT IN (
      'information_schema',
      'performance_schema',
      'mysql',
      'sys'
  )
ORDER BY
    table_schema,
    table_name;

-- Character columns in user schemas.
SELECT
    table_schema,
    table_name,
    column_name,
    character_set_name,
    collation_name
FROM information_schema.columns
WHERE character_set_name IS NOT NULL
  AND table_schema NOT IN (
      'information_schema',
      'performance_schema',
      'mysql',
      'sys'
  )
ORDER BY
    table_schema,
    table_name,
    ordinal_position;