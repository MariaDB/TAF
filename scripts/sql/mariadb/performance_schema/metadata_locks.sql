-- ============================================================================
-- MariaDB Performance Schema Metadata Locks
-- ============================================================================

SELECT
    object_type,
    object_schema,
    object_name,
    lock_type,
    lock_duration,
    lock_status,
    source,
    owner_thread_id,
    owner_event_id
FROM performance_schema.metadata_locks
ORDER BY
    object_schema,
    object_name,
    owner_thread_id,
    owner_event_id;