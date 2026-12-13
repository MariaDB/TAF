# MariaDB SQL Performance Investigation Toolkit

This directory contains reusable SQL collectors for MariaDB performance testing, regression investigation, and MDEV analysis in the Test Automation Framework (TAF).

The purpose of these SQL files is not simply to collect large amounts of server information. They are intended to help answer practical performance-investigation questions:

- Did the MariaDB configuration change?
- Are the two databases actually equivalent?
- Did character set or collation behavior change?
- Is the optimizer working from different statistics?
- Is the slower build doing more work?
- Which SQL statements are consuming the most time?
- Is MariaDB waiting or contending?
- Is the performance difference related to file or table I/O?
- Is metadata locking involved?
- What changed between a known-good and known-bad build?

Most collectors are intentionally generic. They should be useful regardless of the workload, benchmark, database schema, or test suite being used.

The SQL files can be executed individually when investigating a specific area, or through the combined MDEV snapshot files when collecting a broader performance snapshot.

---

# Start Here

When beginning a new performance regression investigation, start with the least intrusive evidence collection.

The first question should always be:

> Is this a repeatable software regression, or did the environment, configuration, schema, statistics, or workload change?

## Standard MDEV Performance Snapshot

```text
mdev/mdev_performance_snapshot.sql
```

This is the normal starting point.

It combines the generic collectors that do not require Performance Schema instrumentation.

The snapshot collects information covering:

- Global MariaDB configuration
- Important global status counters
- Session performance counters
- Character sets and collations
- Engine-independent optimizer statistics
- InnoDB persistent statistics
- Schema column definitions
- Index definitions and cardinality
- Table and index storage sizes

Run the same snapshot against the known-good and known-bad builds and compare the resulting output.

This provides a broad first look at whether the two databases are actually operating under equivalent conditions.

---

## Full MDEV Performance Snapshot

```text
mdev/mdev_performance_snapshot_full.sql
```

Use the full snapshot when Performance Schema is enabled and deeper instrumentation is required.

The full snapshot includes the normal snapshot information plus:

- Statement digest timing
- Statement execution counts
- File I/O activity
- Table I/O activity
- Synchronization waits
- Server execution stages
- Metadata locks

Performance Schema instrumentation can introduce additional overhead, so the normal snapshot should generally be used first.

If the initial investigation does not explain the regression, Performance Schema can be enabled and the full snapshot collected.

This provides a clean progression:

```text
Normal snapshot
      |
      v
Compare good vs bad
      |
      v
Something suspicious?
      |
      +--> Investigate that subsystem directly
      |
      v
Still unexplained?
      |
      v
Enable Performance Schema
      |
      v
Full snapshot
```

---

# Quick Investigation Guide

The following sections are organized by the question being investigated rather than by directory.

---

# Did the MariaDB Configuration Change?

Use:

```text
status/global_variables_dump.sql
status/global_status_core.sql
```

## `status/global_variables_dump.sql`

### Provides

A sorted dump of MariaDB global system variables.

The output provides a configuration fingerprint of the running server.

### Use When

Use this early when:

- Comparing two MariaDB versions.
- Comparing two commits.
- A regression appears after an upgrade.
- Two apparently identical tests produce different results.
- A server default may have changed.
- You want the exact configuration preserved with the benchmark results.

### What It Tells You

This helps determine whether the good and bad builds are actually running with equivalent server configuration.

A configuration difference can easily look like a source-code performance regression.

### Compare Good vs Bad

Look for differences involving:

- Optimizer settings
- InnoDB configuration
- Buffer sizes
- Memory configuration
- Thread configuration
- Statistics behavior
- Character sets
- Collations
- Temporary table configuration
- I/O settings
- Logging
- Durability settings
- Connection behavior

When something differs, determine whether the difference is expected before moving deeper into profiling.

---

## `status/global_status_core.sql`

### Provides

Selected global server status and configuration information, including:

- Server character set
- Server collation
- Connection character set
- Connection collation
- Sort activity
- Temporary table activity
- Handler operations
- InnoDB row activity

### Use When

Use this for a quick comparison of what the server actually did during equivalent workloads.

### What It Tells You

The SQL can expose cases where the slower version is doing more internal work even though the workload itself has not changed.

Examples include:

- More temporary tables
- More disk temporary tables
- More sorting
- Different handler access patterns
- Increased row activity

### Compare Good vs Bad

Do not look only at the absolute values.

Compare how much internal work was required to complete equivalent benchmark work.

A bad build performing substantially more internal operations for the same workload may explain the throughput difference.

---

# Did Character Set or Collation Change?

Use:

```text
character_sets/character_set_collation.sql
```

## `character_sets/character_set_collation.sql`

### Provides

Character set and collation information at several levels:

- Server
- Database
- Table
- Column
- Client
- Connection
- Result

### Use When

Use this early when:

- Comparing MariaDB versions where charset defaults may have changed.
- String-heavy workloads regress.
- ORDER BY performance changes.
- DISTINCT performance changes.
- Range workloads change.
- Temporary table behavior changes.
- Index sizes change.
- Table sizes change.
- The same dataset behaves differently between versions.

### What It Tells You

Character set and collation changes can affect much more than string display.

They can influence:

- Comparison cost
- Sorting
- Index width
- Storage requirements
- Temporary-table behavior
- Query execution paths

This collector tells you whether the good and bad databases are actually using equivalent charset and collation settings throughout the stack.

### Compare Good vs Bad

Look for differences at every level.

Do not assume that matching `character_set_server` means the databases are equivalent.

Compare:

- Server defaults
- Database defaults
- Individual table collations
- Individual column collations
- Client character set
- Connection character set
- Connection collation
- Result character set

If character behavior is suspicious, explicitly testing Latin1 against the UTF8 configuration can be a useful controlled experiment.

---

# Are the Databases Actually Equivalent?

Use:

```text
storage/schema_columns.sql
storage/schema_indexes.sql
storage/storage_sizes.sql
statistics/innodb_statistics.sql
```

These are especially important when the same dataset unexpectedly takes longer to load or occupies significantly more storage in one build.

---

## `storage/schema_columns.sql`

### Provides

Column definitions for user schemas, including:

- Schema
- Table
- Column position
- Column name
- Column type
- Nullability
- Default value
- Character set
- Collation
- Key information
- Additional column attributes

### Use When

Use this when:

- Two supposedly identical databases behave differently.
- Table size changed.
- Load time changed.
- Character set behavior changed.
- A query plan changed unexpectedly.
- You need to confirm that schema creation produced the same result.

### What It Tells You

This tells you whether the table definitions themselves differ between good and bad environments.

A small schema difference can produce a large performance difference.

### Compare Good vs Bad

Look for changes in:

- Data types
- Column lengths
- Character sets
- Collations
- Nullability
- Generated-column attributes
- Defaults
- Key markings
- Other column attributes

---

## `storage/schema_indexes.sql`

### Provides

Index definitions and optimizer-visible index information, including:

- Schema
- Table
- Index name
- Uniqueness
- Column position within the index
- Column name
- Index collation
- Cardinality
- Prefix length
- Nullability
- Index type

### Use When

Use this when:

- Execution plans differ.
- Index selection differs.
- Table size differs.
- Load time changes.
- Range query performance changes.
- Point-query performance changes.
- The optimizer appears to estimate the same data differently.

### What It Tells You

This tells you whether both test databases actually have equivalent index structures and whether the optimizer sees similar cardinality.

### Compare Good vs Bad

Look for:

- Missing indexes
- Additional indexes
- Different index column order
- Different prefix lengths
- Different cardinality
- Different uniqueness
- Different index types

A major cardinality difference with identical data is particularly worth investigating.

---

## `storage/storage_sizes.sql`

### Provides

Table and index storage sizing information.

Use this to compare how much physical/logical storage is being consumed by equivalent database objects.

### Use When

Use this when:

- The same data produces different database sizes.
- Loading the same dataset takes significantly longer.
- An upgrade appears to increase storage use.
- Index size may have changed.
- Character set or collation changes are suspected.
- Physical database layout may be contributing to a regression.

### What It Tells You

This helps determine whether the bad build produced a physically different database from the good build.

A significantly larger table or index can affect:

- Memory residency
- Cache effectiveness
- Page access
- I/O
- Load time
- Scan cost

### Compare Good vs Bad

Look for large differences in:

- Table size
- Index size
- Total size

If identical logical data becomes dramatically larger, investigate why before assuming the runtime regression originates in query execution.

---

# Is the Optimizer Working With Different Statistics?

Use:

```text
statistics/engine_independent_statistics.sql
statistics/innodb_statistics.sql
```

---

## `statistics/engine_independent_statistics.sql`

### Provides

The current engine-independent statistics configuration and statistics stored in:

```text
mysql.table_stats
mysql.index_stats
mysql.column_stats
```

The collector includes information such as:

- `use_stat_tables` configuration
- Table cardinality
- Index statistics
- Prefix statistics
- Average frequency
- Column minimum values
- Column maximum values
- NULL ratios
- Average column lengths
- Average value frequency
- Histogram size
- Histogram type

### Use When

Use this when:

- Query plans differ.
- Row estimates differ.
- `ANALYZE TABLE` changes performance.
- An upgrade changes optimizer behavior.
- The same schema and data choose different plans.
- Histogram or column-distribution behavior may matter.
- Testing different `use_stat_tables` settings.

### What It Tells You

This shows what engine-independent statistics are available to the optimizer and whether those statistics differ between the good and bad databases.

The optimizer can only make decisions using the information available to it.

Different statistics can cause different plans even when the SQL and data are identical.

### Compare Good vs Bad

Look for differences in:

- Table cardinality
- Index average frequency
- Column frequency
- NULL ratios
- Minimum and maximum values
- Histogram existence
- Histogram size
- Histogram type

Also record the active `use_stat_tables` setting.

Useful controlled experiments may include:

```sql
SET SESSION use_stat_tables='NEVER';
```

```sql
SET SESSION use_stat_tables='PREFERABLY';
```

```sql
SET SESSION use_stat_tables='PREFERABLY_FOR_QUERIES';
```

Change one thing at a time and compare the resulting plan and performance.

---

## `statistics/innodb_statistics.sql`

### Provides

InnoDB persistent table and index statistics.

Table statistics include:

- Estimated row count
- Clustered index size
- Combined secondary index size
- Statistics update time

Index statistics include:

- Index name
- Statistic name
- Statistic value
- Statistics sample size
- Statistic description
- Statistics update time

### Use When

Use this when:

- Execution plans changed.
- Estimated row counts changed.
- Index selection changed.
- `ANALYZE TABLE` affects performance.
- The same dataset produces different optimizer behavior.
- Table or index size appears different.
- Different statistics sampling may be involved.

### What It Tells You

This shows the InnoDB statistics the optimizer has available.

It helps answer:

> Is the optimizer making a different decision because it was given different information?

### Compare Good vs Bad

Look for differences in:

- `n_rows`
- `clustered_index_size`
- `sum_of_other_index_sizes`
- `stat_value`
- `sample_size`
- Statistics update state

If the schema and data are supposedly identical but these values differ substantially, investigate statistics before moving deeper into source profiling.

---

# Is the Bad Build Doing More Work?

Use:

```text
status/session_status_performance.sql
status/global_status_core.sql
```

## `status/session_status_performance.sql`

### Provides

Session-level performance counters covering:

- Temporary tables
- Disk temporary tables
- Sorting
- Select behavior
- Handler operations
- Rows
- Table locks

It also reports relevant configuration including:

- `in_predicate_conversion_threshold`
- `tmp_table_size`
- `max_heap_table_size`
- `tmpdir`

### Use When

Use this when:

- Throughput dropped but SQL did not change.
- Execution plans appear similar.
- Character set or collation changed.
- Temporary-table behavior is suspected.
- Sorting behavior may have changed.
- A range or IN predicate behaves differently.
- The slower build appears to consume more CPU.
- You suspect the server is simply doing more work.

### What It Tells You

This can show that two builds execute the same SQL but perform different amounts or types of internal work.

For example, one build might:

- Create more temporary tables
- Spill more temporary tables to disk
- Sort more rows
- Perform more handler reads
- Perform more scans
- Perform additional range operations

That can explain a regression even when the high-level execution plan appears unchanged.

### Compare Good vs Bad

Compare the counter changes produced by equivalent workloads.

The useful question is not:

> Which counter is largest?

It is:

> Which counters increased substantially in the slower build for the same completed work?

---

# Which SQL Is Consuming the Time?

Requires Performance Schema.

Use:

```text
performance_schema/digest_cpu_cost.sql
performance_schema/digest_statements_top20.sql
```

---

## `performance_schema/digest_cpu_cost.sql`

### Provides

The top 20 normalized SQL statement digests ordered by accumulated statement execution time.

The output includes:

- Normalized SQL digest text
- Execution count
- Total accumulated wait time
- Average wait time
- Maximum wait time

### Use When

Use this when:

- A mixed workload regresses.
- You need to determine which SQL family accounts for most of the server time.
- Overall throughput dropped but you do not yet know which statement type is responsible.
- One query type may have become disproportionately expensive.

### What It Tells You

Statements with different literal values are grouped into normalized digest forms.

This allows a workload containing millions of individual statements to be reduced into the SQL patterns consuming the most accumulated execution time.

### Compare Good vs Bad

Look for:

- The same digest consuming substantially more total time.
- Increased average time.
- Increased maximum time.
- Execution counts changing unexpectedly.
- A digest appearing near the top only in the bad build.

This helps narrow a broad benchmark regression into a specific SQL path.

---

## `performance_schema/digest_statements_top20.sql`

### Provides

The top 20 normalized SQL statement digests ranked by accumulated statement time.

The output includes:

- Statement digest
- Execution count
- Total execution time
- Average execution time

### Use When

Use this to understand the workload composition and identify the statement families consuming the largest amount of time.

### What It Tells You

This helps answer:

> Which kinds of statements dominate this workload?

and:

> Did the relative cost of those statements change between builds?

### Compare Good vs Bad

Compare:

- Execution count
- Total accumulated time
- Average execution time
- Digest ranking

If execution counts remain similar but average time increases, the same operation became more expensive.

If execution counts themselves change, investigate why the workload or execution behavior changed.

---

# Is MariaDB Waiting or Contending?

Requires Performance Schema.

Use:

```text
performance_schema/global_waits_top30.sql
performance_schema/global_waits_full.sql
performance_schema/global_stages_top30.sql
performance_schema/global_stages_full.sql
performance_schema/metadata_locks.sql
```

---

## `performance_schema/global_waits_top30.sql`

### Provides

The top 30 synchronization wait events ordered by accumulated wait time.

The output includes:

- Wait event
- Wait count
- Total accumulated wait time
- Average wait time

### Use When

Use this when:

- CPU usage does not explain the performance loss.
- Throughput falls as concurrency increases.
- Lock or mutex contention is suspected.
- A scalability regression appears at higher thread counts.
- `perf` indicates synchronization-related hot paths.

### What It Tells You

This helps identify the synchronization objects where MariaDB threads spend time waiting.

A regression may not mean that individual SQL operations are inherently slower. Threads may simply be spending more time waiting for shared resources.

### Compare Good vs Bad

Look for:

- New synchronization waits
- Large increases in wait count
- Large increases in total wait time
- Increased average wait time
- A wait event becoming dominant only in the bad build

---

## `performance_schema/global_waits_full.sql`

### Provides

The complete global Performance Schema wait summary rather than only the top synchronization waits.

The output includes:

- Event name
- Count
- Total wait time
- Average wait time
- Maximum wait time

### Use When

Use this after the top-30 view indicates that waits matter but does not provide enough detail.

### What It Tells You

This provides the wider wait picture and helps find important events that may not appear in the shortened report.

### Compare Good vs Bad

Focus on waits that materially change between versions rather than simply reading the largest absolute values.

---

## `performance_schema/global_stages_top30.sql`

### Provides

The top 30 server execution stages ordered by accumulated stage time.

The output includes:

- Stage name
- Execution count
- Total accumulated time
- Average time

### Use When

Use this when:

- You need to know which phase of server processing consumes additional time.
- Statement timing shows a regression but does not explain which execution phase changed.
- Query execution behavior appears different even though SQL and schema match.

### What It Tells You

Stages can help narrow the regression from:

> SQL became slower

to:

> A particular server processing stage became more expensive or occurs more frequently.

### Compare Good vs Bad

Look for:

- Stage counts increasing.
- Total stage time increasing.
- Average stage time increasing.
- A stage becoming significant only in the bad build.

---

## `performance_schema/global_stages_full.sql`

### Provides

The complete global stage summary including:

- Event name
- Execution count
- Total time
- Average time
- Maximum time

### Use When

Use this when the top-30 stage list is insufficient or when a detailed stage comparison is required.

### What It Tells You

This provides the complete stage picture for deeper comparison between builds.

---

## `performance_schema/metadata_locks.sql`

### Provides

Current metadata locks including:

- Object type
- Schema
- Object name
- Lock type
- Lock duration
- Lock status
- Instrumentation source
- Owner thread
- Owner event

### Use When

Use this when:

- Statements unexpectedly wait.
- DDL or schema operations interact with the workload.
- Table access appears blocked.
- A concurrency problem is not explained by normal row locking.
- Metadata lock contention is suspected.

### What It Tells You

This identifies which database objects have metadata locks and which threads own those locks.

It can help distinguish query execution problems from sessions waiting for metadata access.

### Compare Good vs Bad

Look for:

- Locks present only in the bad run.
- Waiting or pending locks.
- Locks held for unexpectedly long portions of the workload.
- Objects repeatedly involved in contention.

Because this collector represents current lock state, timing matters. A lock must exist when the collector executes in order to appear.

---

# Is It I/O?

Requires Performance Schema.

Use:

```text
performance_schema/file_io_top20.sql
performance_schema/table_io_top20.sql
```

---

## `performance_schema/file_io_top20.sql`

### Provides

The 20 individual files with the highest accumulated Performance Schema file-I/O wait time.

The output includes:

- File name
- I/O event type
- Read operation count
- Write operation count
- Total accumulated wait time

### Use When

Use this when:

- The bad build appears to spend more time waiting on storage.
- CPU usage falls while throughput also falls.
- Additional file access is suspected.
- Temporary files may be involved.
- Redo or other database files may be more active.
- Operating-system tools show I/O activity and you need to determine which MariaDB files are involved.

### What It Tells You

This moves the investigation from:

> The machine is doing I/O

to:

> These specific files account for MariaDB's measured I/O activity and wait time.

That can provide an immediate direction for additional investigation.

### Compare Good vs Bad

Look for:

- Files appearing only in the bad run.
- Increased read counts.
- Increased write counts.
- Large increases in total wait time.
- A different file type becoming dominant.

The distinction between **more operations** and **more time for the same number of operations** is important.

More operations may mean that MariaDB is doing additional work.

Similar operation counts with significantly higher wait time may indicate that equivalent work became more expensive.

---

## `performance_schema/table_io_top20.sql`

### Provides

The 20 tables with the highest accumulated table I/O wait time.

The output includes:

- Schema
- Table
- Read operation count
- Write operation count
- Total accumulated wait time

### Use When

Use this when:

- Table access is suspected.
- A workload may touch more rows or pages in one build.
- A plan change may have increased table access.
- You need to identify which database objects account for the I/O workload.

### What It Tells You

This changes the question from:

> Is MariaDB doing more I/O?

to:

> Which tables are receiving more operations or accumulating more I/O wait?

### Compare Good vs Bad

Compare:

- Read counts
- Write counts
- Total wait

Large count differences can indicate that the bad build is doing more table work.

Similar counts with much higher accumulated wait can indicate that equivalent table work became more expensive.

---

## `performance_schema/table_io_waits_test_schema.sql`

### Provides

Table I/O wait information limited to the `test` schema.

The output includes:

- Table name
- Read operations
- Write operations
- Total wait time

### Use When

Use this only when the workload being investigated actually uses the `test` schema and you want a focused table-I/O view.

### What It Tells You

This is a specialized version of the generic table I/O collector.

### Notes

Unlike most SQL in this directory, this file contains an explicit schema assumption:

```text
OBJECT_SCHEMA='test'
```

Do not treat this as a generic collector for arbitrary workloads.

Use `table_io_top20.sql` when a schema-neutral collector is required.

---

# What Is InnoDB Doing Internally?

Use:

```text
innodb/innodb_core_metrics.sql
```

## `innodb/innodb_core_metrics.sql`

### Provides

Selected counters from `information_schema.INNODB_METRICS`, including metrics related to:

- Buffer-pool reads
- Buffer-pool read requests
- Buffer-pool write requests
- Redo log writes
- Redo log write requests
- Redo log waits
- Redo bytes written
- Doublewrite writes
- Doublewrite pages
- Checkpoint age
- Transaction history-list length

### Use When

Use this when:

- The regression appears to involve InnoDB.
- Buffer-pool behavior may have changed.
- Additional physical reads are suspected.
- Redo activity changed.
- Log waits may be involved.
- Write behavior changed.
- Checkpoint behavior is suspicious.
- Purge/history behavior may have changed.

### What It Tells You

This provides a focused view of important InnoDB runtime activity without requiring a huge dump of every InnoDB metric.

### Compare Good vs Bad

For equivalent workloads, look for differences in:

- Physical versus logical read behavior
- Redo activity
- Log waits
- Bytes written
- Doublewrite activity
- Checkpoint pressure
- History-list growth

As with status counters, compare the work required for equivalent benchmark output rather than simply comparing raw totals.

---

# Are Query Plans Different?

The `explain/` directory contains query-specific investigation SQL.

Current example:

```text
explain/explain_sbtest1_range_suite.sql
```

## `explain/explain_sbtest1_range_suite.sql`

### Provides

`EXPLAIN FORMAT=JSON` output for a specific collection of sysbench-style point, range, ORDER BY, DISTINCT, and aggregate queries.

### Use When

Use this file only for the workload it was written to investigate.

It is not intended as a generic MDEV collector.

### What It Tells You

It provides the optimizer's planned execution strategy for those specific queries.

Compare between good and bad builds for differences in:

- Access method
- Selected index
- Estimated rows
- Conditions
- Sorting
- Range handling
- Other optimizer decisions

### Important

A matching `EXPLAIN` plan does not prove that two versions perform the same amount of work.

When the execution plan looks the same but performance differs, continue with actual execution analysis, status counters, Performance Schema, or system profiling.

---

# Query-Specific Tools Not Included in the Generic Snapshot

Some of the most valuable optimizer tools require an actual SQL statement.

They should therefore be applied to the query involved in the MDEV instead of being embedded into a generic snapshot.

## `EXPLAIN FORMAT=JSON`

Use when asking:

> Did the optimizer choose a different execution plan?

Example:

```sql
EXPLAIN FORMAT=JSON
SELECT ...;
```

Compare the good and bad builds.

---

## `ANALYZE FORMAT=JSON`

Use when asking:

> Did the optimizer estimates match what actually happened?

Example:

```sql
ANALYZE FORMAT=JSON
SELECT ...;
```

This executes the statement and adds actual execution information.

It is especially useful when the `EXPLAIN` plans appear similar but runtime performance differs.

Look for differences between estimated and actual row processing and for execution nodes consuming unexpectedly large amounts of time.

---

## Optimizer Trace

Use when asking:

> Why did the optimizer choose this plan?

Example:

```sql
SET optimizer_trace='enabled=on';

SELECT ...;

SELECT *
FROM information_schema.optimizer_trace\G

SET optimizer_trace='enabled=off';
```

Use optimizer trace after identifying an optimizer decision that requires deeper explanation.

---

# Suggested MDEV Investigation Flow

The SQL tools are most useful when applied progressively.

## 1. Confirm the regression

Before profiling:

- Reproduce multiple times.
- Compare absolute and relative throughput.
- Record run-to-run variation.
- Identify known-good and known-bad versions or commits.
- Retest the boundary.
- Reverse test order where appropriate.
- Preserve server startup and error logs.

Ask:

> Is this repeatable?

---

## 2. Collect the normal snapshot

Run:

```text
mdev/mdev_performance_snapshot.sql
```

against both good and bad builds.

Look first for easy explanations:

- Configuration differences
- Charset/collation differences
- Schema differences
- Index differences
- Storage-size differences
- Statistics differences
- Temporary-table differences
- Sorting differences
- Handler-operation differences

These are the low-hanging fruit.

Do this before reaching immediately for a profiler.

---

## 3. Compare the actual SQL and plans

Confirm that equivalent SQL is being executed.

Compare:

```sql
EXPLAIN FORMAT=JSON
```

and when useful:

```sql
ANALYZE FORMAT=JSON
```

If optimizer reasoning needs deeper investigation, use optimizer trace.

---

## 4. Investigate statistics

If estimates or plans appear suspicious, use:

```text
statistics/engine_independent_statistics.sql
statistics/innodb_statistics.sql
```

Controlled tests may include different `use_stat_tables` settings and deliberate `ANALYZE TABLE` testing.

Record the state before and after changing statistics.

---

## 5. Look for additional work

Use:

```text
status/session_status_performance.sql
```

Ask:

> Is the bad build doing more internal work to complete the same external workload?

Look for additional:

- Temporary tables
- Disk temporary tables
- Sort operations
- Rows processed
- Handler operations
- Scans

---

## 6. Enable Performance Schema if needed

If the regression remains unexplained and deeper server instrumentation is needed, enable Performance Schema and run:

```text
mdev/mdev_performance_snapshot_full.sql
```

Then determine whether the additional time is associated with:

- Particular SQL digests
- Synchronization waits
- Execution stages
- File I/O
- Table I/O
- Metadata locking

---

## 7. Move outside SQL when SQL evidence is not enough

The SQL toolkit does not replace operating-system profiling.

If the database-level evidence does not explain where the additional time is spent, continue with tools such as:

```text
perf stat
perf record
perf report
perf annotate
```

and, where appropriate:

```text
eBPF / BCC
iostat
vmstat
mpstat
pidstat
numastat
```

The SQL collectors answer:

> What is MariaDB doing differently?

System profiling helps answer:

> Where is the additional CPU or elapsed time actually being spent?

Both perspectives are useful.

---

# Using the Snapshot Files With TAF

TAF supports SQL execution hooks around test setup and run iterations.

Available properties include:

```properties
taf.exec_sql_file_before_test_setup=null
taf.exec_sql_file_after_test_setup=null

taf.exec_sql_file_before_run_iter=null
taf.exec_sql_file_after_run_iter=null
```

For example, a normal performance snapshot can be captured as part of a run with:

```properties
taf.exec_sql_file_after_run_iter=./sql/mariadb/mdev/mdev_performance_snapshot.sql
```

When deeper Performance Schema instrumentation is enabled:

```properties
taf.exec_sql_file_after_run_iter=./sql/mariadb/mdev/mdev_performance_snapshot_full.sql
```

TAF's SQL hook execution writes the SQL output into the test results directory.

This makes the diagnostic information part of the benchmark evidence rather than something that must be collected manually afterward.

---

# Directory Overview

```text
sql/mariadb/
|
+-- character_sets/
|   +-- character_set_collation.sql
|
+-- explain/
|   +-- explain_sbtest1_range_suite.sql
|
+-- innodb/
|   +-- innodb_core_metrics.sql
|
+-- mdev/
|   +-- mdev_performance_snapshot.sql
|   +-- mdev_performance_snapshot_full.sql
|
+-- performance_schema/
|   +-- digest_cpu_cost.sql
|   +-- digest_statements_top20.sql
|   +-- file_io_top20.sql
|   +-- global_stages_full.sql
|   +-- global_stages_top30.sql
|   +-- global_waits_full.sql
|   +-- global_waits_top30.sql
|   +-- metadata_locks.sql
|   +-- table_io_top20.sql
|   +-- table_io_waits_test_schema.sql
|
+-- statistics/
|   +-- engine_independent_statistics.sql
|   +-- innodb_statistics.sql
|
+-- status/
|   +-- global_status_core.sql
|   +-- global_variables_dump.sql
|   +-- session_status_performance.sql
|
+-- storage/
    +-- schema_columns.sql
    +-- schema_indexes.sql
    +-- storage_sizes.sql
```

---

# Which File Do I Need?

If you do not yet know:

```text
mdev/mdev_performance_snapshot.sql
```

If Performance Schema is enabled and you want the broadest SQL snapshot:

```text
mdev/mdev_performance_snapshot_full.sql
```

If configuration might differ:

```text
status/global_variables_dump.sql
status/global_status_core.sql
```

If charset or collation might differ:

```text
character_sets/character_set_collation.sql
```

If schema or index definitions might differ:

```text
storage/schema_columns.sql
storage/schema_indexes.sql
```

If the database suddenly became larger:

```text
storage/storage_sizes.sql
statistics/innodb_statistics.sql
```

If optimizer statistics might differ:

```text
statistics/engine_independent_statistics.sql
statistics/innodb_statistics.sql
```

If the bad build appears to be doing more work:

```text
status/session_status_performance.sql
```

If you need to identify expensive SQL:

```text
performance_schema/digest_cpu_cost.sql
performance_schema/digest_statements_top20.sql
```

If contention or waits are suspected:

```text
performance_schema/global_waits_top30.sql
performance_schema/global_stages_top30.sql
```

If you want every stage or wait rather than only the highest ones:

```text
performance_schema/global_waits_full.sql
performance_schema/global_stages_full.sql
```

If file I/O is suspected:

```text
performance_schema/file_io_top20.sql
```

If table I/O is suspected:

```text
performance_schema/table_io_top20.sql
```

If metadata locking is suspected:

```text
performance_schema/metadata_locks.sql
```

If InnoDB internals are suspicious:

```text
innodb/innodb_core_metrics.sql
```

If query-plan behavior is suspicious:

```text
EXPLAIN FORMAT=JSON
ANALYZE FORMAT=JSON
optimizer_trace
```

using the actual SQL involved in the regression.

---

# General Comparison Rule

For performance investigations, raw numbers alone are rarely enough.

Whenever possible, compare the counters against equivalent completed work.

For example:

```text
Good build:
    1,000,000 operations
    X internal reads

Bad build:
    1,000,000 operations
    2X internal reads
```

That is much more meaningful than observing that both servers performed a large number of reads.

The same principle applies to:

- Handler operations
- Temporary tables
- Sorts
- File I/O
- Table I/O
- Wait counts
- Stage counts
- CPU time
- Rows examined

The recurring question is:

> Did the bad build perform more work, or did the same work become more expensive?

That distinction often determines where the investigation should go next.

---

# Keep the Investigation Controlled

When testing a hypothesis:

1. Change one variable at a time.
2. Run the same workload.
3. Preserve the configuration.
4. Compare against the known-good and known-bad baseline.
5. Restore the original state.
6. Confirm that the original behavior returns.

Examples include testing:

- Character set
- Collation
- `use_stat_tables`
- Statistics present versus absent
- `ANALYZE TABLE`
- Optimizer switches
- `in_predicate_conversion_threshold`
- Temporary-table configuration
- Performance Schema enabled versus disabled

The purpose is not simply to make the benchmark faster.

The purpose is to determine **why the performance changed**.

---

# Choosing When to Execute SQL Collectors

TAF provides four SQL execution hooks. The important difference between them is **when the SQL is executed relative to test setup and the measured run**.

```properties
###############################################################################
# SQL Files execution
###############################################################################

# Before test setup <path/to/sql/file>
taf.exec_sql_file_before_test_setup=null

# After test setup <path/to/sql/file>
taf.exec_sql_file_after_test_setup=null

# Before run iteration <path/to/sql/file>
taf.exec_sql_file_before_run_iter=null

# After run iteration <path/to/sql/file>
taf.exec_sql_file_after_run_iter=null
```

Choosing the correct hook depends on what you are trying to learn.

---

## `taf.exec_sql_file_before_test_setup`

Runs the configured SQL file **before test setup begins**.

### Use When

Use this when you want to capture the database state before the test suite prepares or changes the workload environment.

This can be useful for questions such as:

- What did the database look like before test setup?
- Did test setup change statistics?
- Did test setup change schema or indexes?
- Did loading or preparing the test data change storage size?
- Did test setup alter character set or collation state?

### Good Uses

Useful collectors include:

```text
storage/schema_columns.sql
storage/schema_indexes.sql
storage/storage_sizes.sql
statistics/engine_independent_statistics.sql
statistics/innodb_statistics.sql
character_sets/character_set_collation.sql
```

This hook is particularly useful when comparing **before setup versus after setup**.

---

## `taf.exec_sql_file_after_test_setup`

Runs the configured SQL file **after test setup has completed**.

### Use When

Use this when you want to know the exact database state that the benchmark is about to use.

This is a very useful point for performance-regression investigations because test data has been prepared, schema creation has completed, indexes should be present, and statistics may have been created or changed.

### Good Uses

This is a good place for:

```text
mdev/mdev_performance_snapshot.sql
```

or targeted collectors such as:

```text
storage/schema_columns.sql
storage/schema_indexes.sql
storage/storage_sizes.sql
statistics/engine_independent_statistics.sql
statistics/innodb_statistics.sql
character_sets/character_set_collation.sql
```

### Questions This Hook Can Help Answer

- Did the same test setup create the same schema in both versions?
- Are index definitions and cardinalities comparable?
- Did the same data produce different table or index sizes?
- Are optimizer statistics different immediately after setup?
- Did character set or collation defaults affect the resulting database?

For investigations involving unexpectedly different **load time, database size, schema, indexes, or statistics**, this is one of the most useful hooks.

---

## `taf.exec_sql_file_before_run_iter`

Runs the configured SQL file **immediately before a test run iteration**.

### Use When

Use this when you want a baseline representing the database immediately before the measured workload.

This provides the **before** side of a before/after comparison.

### Good Uses

A normal MDEV snapshot can be useful here:

```text
mdev/mdev_performance_snapshot.sql
```

Targeted collectors may also be useful depending on the investigation.

### Questions This Hook Can Help Answer

- What were the statistics before the workload ran?
- What were the relevant status counters before the workload?
- What was the table/index state before the workload?
- Did something change between iterations?
- What state did this particular iteration begin with?

When paired with `taf.exec_sql_file_after_run_iter`, this hook can help determine **what changed while the workload was actually running**.

---

## `taf.exec_sql_file_after_run_iter`

Runs the configured SQL file **after a test run iteration completes**.

### Use When

This is generally the most useful hook for understanding what happened during a performance run.

Use it when you want evidence describing the server after completing the measured workload.

### Good Uses

For normal investigations:

```properties
taf.exec_sql_file_after_run_iter=./sql/mariadb/mdev/mdev_performance_snapshot.sql
```

When Performance Schema is intentionally enabled:

```properties
taf.exec_sql_file_after_run_iter=./sql/mariadb/mdev/mdev_performance_snapshot_full.sql
```

### Questions This Hook Can Help Answer

- Did the bad build create more temporary tables?
- Did it perform more sorts?
- Did handler activity change?
- Did statistics change during the run?
- Which SQL digests consumed the most accumulated time?
- Which waits accumulated?
- Which stages consumed time?
- Which files experienced I/O?
- Which tables accounted for I/O activity?

This is usually the best single hook when you want **one diagnostic snapshot associated with each completed run iteration**.

---

# Using Before and After Hooks Together

The hooks become especially useful when the same collector is executed before and after a lifecycle stage.

For example:

```properties
taf.exec_sql_file_before_run_iter=./sql/mariadb/mdev/mdev_performance_snapshot.sql
taf.exec_sql_file_after_run_iter=./sql/mariadb/mdev/mdev_performance_snapshot.sql
```

This provides two views:

```text
Before workload
      |
      v
Measured test iteration
      |
      v
After workload
```

The resulting comparison can help distinguish existing state from activity associated with the workload.

Similarly:

```properties
taf.exec_sql_file_before_test_setup=./sql/mariadb/mdev/mdev_performance_snapshot.sql
taf.exec_sql_file_after_test_setup=./sql/mariadb/mdev/mdev_performance_snapshot.sql
```

can help investigate changes introduced during test setup or data loading.

---

# Quick Hook Selection

If the question is:

**What changed during database/test setup?**

Use:

```text
before_test_setup
after_test_setup
```

**What state exists immediately before the measured workload?**

Use:

```text
before_run_iter
```

**What does the server look like after the measured workload?**

Use:

```text
after_run_iter
```

**What changed specifically during the measured workload?**

Use both:

```text
before_run_iter
after_run_iter
```

**I just want one useful MDEV diagnostic snapshot per completed run.**

Start with:

```properties
taf.exec_sql_file_after_run_iter=./sql/mariadb/mdev/mdev_performance_snapshot.sql
```

If deeper Performance Schema instrumentation is required, enable Performance Schema and use:

```properties
taf.exec_sql_file_after_run_iter=./sql/mariadb/mdev/mdev_performance_snapshot_full.sql
```

The key is to choose the hook based on the question being investigated rather than automatically collecting everything at every lifecycle point.

---

# Growing This Toolkit

This directory should grow from real investigations rather than from collecting SQL for its own sake.

When an MDEV exposes another useful diagnostic question:

1. Determine whether the information is generally useful.
2. Create a generic collector when possible.
3. Avoid hardcoding workload-specific schemas or table names into generic collectors.
4. Add the collector to the appropriate MDEV snapshot when it belongs in routine evidence collection.
5. Document what the collector provides and when it should be used.

Workload-specific SQL belongs in specialized files, such as the existing `explain/` examples.

The generic collectors should remain reusable across MariaDB performance investigations.

---

Happy benchmarking!