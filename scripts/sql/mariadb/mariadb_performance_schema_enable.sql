-- ============================================================================
-- MariaDB Performance Schema Enable
-- ============================================================================
--
-- Purpose:
--     Enable Performance Schema instruments, consumers, and objects for
--     performance investigation and diagnostic collection.
--
-- Usage:
--     Run after test setup and before measured test iterations.
--
-- Notes:
--     Performance Schema itself must already be enabled in the MariaDB
--     server configuration before startup.
-- ============================================================================

UPDATE performance_schema.setup_instruments
   SET ENABLED = 'YES',
       TIMED   = 'YES';

UPDATE performance_schema.setup_consumers
   SET ENABLED = 'YES';

UPDATE performance_schema.setup_objects
   SET ENABLED = 'YES',
       TIMED   = 'YES';