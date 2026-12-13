-- ============================================================================
-- MariaDB Session Performance Status
-- ============================================================================

SHOW SESSION STATUS LIKE 'Created_tmp%';

SHOW SESSION STATUS LIKE 'Sort%';

SHOW SESSION STATUS LIKE 'Select%';

SHOW SESSION STATUS LIKE 'Handler%';

SHOW SESSION STATUS LIKE 'Rows%';

SHOW SESSION STATUS LIKE 'Table_locks%';

SHOW VARIABLES LIKE 'in_predicate_conversion_threshold';

SHOW VARIABLES LIKE 'tmp_table_size';

SHOW VARIABLES LIKE 'max_heap_table_size';

SHOW VARIABLES LIKE 'tmpdir';