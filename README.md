# TAF-Perl - Test Automation Framework

TAF-Perl is a database-generic, extensible benchmarking, performance investigation, and test automation framework written in Perl.

TAF is not a benchmark itself. It provides the automation framework around benchmark and test clients such as sysbench and HammerDB, allowing repeatable database setup, workload execution, version and commit comparison, performance investigation, profiling, result collection, reporting, and automated performance change detection through the TAF Results Backend.

TAF is designed to keep the framework and test methodology independent of a specific database engine. Database-specific behavior is provided through database plugins, SQL dialects, properties, scripts, and other integration components.

TAF currently provides database integration for:

- MariaDB
- MySQL
- PostgreSQL

MariaDB currently has the deepest investigation integration, including the source-commit build workflow used for MariaDB Foundation performance investigations. The same TAF architecture allows equivalent capabilities to be developed for MySQL, PostgreSQL, or another database without redesigning the framework itself.

TAF is developed under the MariaDB Foundation as open-source tooling for repeatable database benchmarking, performance investigation, automated change detection, and reproducible testing.

---

## What TAF Does

TAF coordinates the lifecycle surrounding database performance testing and investigation.

Depending on the configured test case and action, TAF can:

- configure database servers
- initialize and start database installations
- prepare test data
- execute configurable warmup workloads
- run workloads across multiple thread counts
- execute multiple measured iterations
- preserve prepared databases between iterations
- monitor database CPU activity between test phases
- apply CPU affinity when required
- execute SQL files at defined points in the test lifecycle
- collect database and system information
- collect database performance and diagnostic information
- capture profiling data
- generate result reports
- archive test configuration and metadata
- walk multiple existing database installations
- build selected database source commits
- install completed source builds
- execute workloads across selected commit histories
- compare results across versions, configurations, and commits
- store result data for historical comparison and automated performance change detection

TAF properties describe the test case. The goal is to keep the workload, database configuration, execution controls, collection settings, and investigation details together so that a result can be understood and reproduced later.

---
## Directory Structure

The TAF source and working tree is organized around database integration, workload clients, reusable SQL, properties, profiling, reporting, build automation, database installations, and test artifacts.

```text
taf-perl/
  taf.pl
  LICENSE
  README.md
  TAF-PERL_QuickStart.pdf

  archive/
    (run artifacts and archived test outputs)

  client_source/
    BMK/
    hammerdb/
    sysbench-lua/
    template/

  data/
    (database runtime files created during test execution)

    runtime/
      (per-run database runtime directory created by TAF)
      (contains DB socket file, pid file, error log, and temporary outputs)
      (used by init/start/stop routines for MariaDB/MySQL/PostgreSQL)
      (isolated per test case to keep database runtime state controlled)

  database_config_files/
    mariadb/
    mysql/
    postgresql/

  database_software_installs/
    (TAF-managed database installations)
    (allows multiple database versions and source builds to coexist)

  external_tools/
    (optional external utilities)

  help/
    (TAF help and documentation)

  libs/
    database_libs/
    profile_libs/
    reporter_libs/
    script_tools_lib/
    sql_libs/
    taf_libs/
      TAF/

  logs/
    (build and test execution logs)

  properties/
    default/
    examples/

    mariadb/
      mdevs/
      profiles/
      scale/
      tidesdb/
      hammerdb_tprocc.properties
      hammerdb_tproch.properties
      sysbench_lua_tidesdb.properties
      sysbench_lua.properties

    mysql/
    postgresql/

  reports/
    (generated reports)

  results/
    (test results and collected test artifacts)

  scripts/
    build/
    collectors/
    hammerdb/
    mariadb/
    memory/
    sql/

    RenameResultsTestCaseTag.sh
    ResultsCompareRaw.pl
    ResultsCompareTprochRaw.pl
    ResultsReportRaw.pl

  test_suites/
    hammerdb-tprocc.pm
    hammerdb-tproch.pm
    sysbench-lua.pm
    test_suite_template.pm

  tmp/
    (temporary working files)
   ```


## Database-Generic Design

TAF is designed around the idea that the automation framework should not be tied to one database engine.

The TAF core manages the common testing and investigation lifecycle. Database-specific behavior is separated into integration components such as:

- database plugins
- SQL dialects and SQL collectors
- database properties
- initialization and lifecycle handling
- workload-client configuration
- optional database-specific utilities
- optional source-build scripts

This separation allows the same general testing methodology to be applied to different database engines while still allowing each engine to use the configuration and behavior appropriate for that database.

For example, a MariaDB and MySQL test can use the same:

- workload
- dataset size
- thread progression
- duration
- iteration count
- warmup methodology
- host
- reporting workflow

while retaining different database configuration where the engines require it.

TAF currently provides integration for MariaDB, MySQL, and PostgreSQL. Additional database engines can be integrated by providing the database-specific components required by the desired test suite and workflow.

The goal is not to make different database engines artificially identical. The goal is to provide a common, repeatable framework in which database-specific implementations can be tested using a consistent methodology.

---

### Test Suite Interface

A TAF test suite implements a defined set of lifecycle, result-processing, metadata, configuration, and execution-control routines.

#### Core Lifecycle

Each test suite may implement the following lifecycle routines:

- `PreTestSetup`
- `TestSetup`
- `TestRun`
- `TestPost`
- `TestCleanup`
- `TestSuiteCleanup`

#### Results

Test suites may implement result processing through:

- `ParseResults`

#### Client and Build Information

Test suites may implement the following client and version-related routines:

- `BuildClient`
- `GetTestClientVersion`
- `GetTestSuiteRevision`
- `GetTestSuiteVersion`

#### Test Configuration

Test suites may implement the following test-selection and configuration routines:

- `GetDefaultTests`
- `GetLegalTests`
- `StrictTestValidation`
- `TSParseProperty`
- `Help`

#### Execution Information and Control

Test suites may implement the following execution-related routines:

- `GetTestDuration`
- `GetThreads`
- `InstancesEnabled`
- `MultiThreadEnabled`

## Supported Test Suites

- hammerdb-tpcc.pm
- hammerdb-tpch.pm
- sysbench-lua.pm
- template.pm

## Getting Started

Clone the repository:

<TBA>

Show help:

    cd taf-perl
    perl taf.pl --help

Run a sample test:

    perl taf.pl --prop=./properties/examples/test_01.template_hello.properties

Advanced example:

    perl taf.pl --prop=./properties/examples/test_01.template_hello.properties \
        --iter=1 --threads=2,128 --tools-debug \
        --skip-test-setup --duration=10



## Database Benchmarking

TAF provides a common automation framework around supported workload generators rather than implementing benchmark workloads itself.

Current test-suite integrations include:

- HammerDB TPROC-C
- HammerDB TPROC-H
- sysbench Lua workloads
- TAF test-suite template support

A test case can define thread counts, duration, iterations, database configuration, warmup behavior, test setup behavior, reporting, profiling, CPU controls, SQL hooks, and workload-specific settings.

Example:

```properties
taf.test_suite=sysbench-lua
taf.tests=UPDATE_KEY
taf.threads=8,16,32,64,128,256
taf.duration=340
taf.iterations=1
```

The same TAF framework can therefore be used for benchmark runs, scale testing, release comparisons, database comparisons, and deeper performance investigations.

---

## Database Support

### MariaDB

MariaDB currently has the most extensive database-specific performance investigation support within TAF.

MariaDB properties are maintained under:

```text
properties/mariadb/
```

Current property areas include:

```text
mdevs/
profiles/
scale/
tidesdb/
```

Additional MariaDB property files provide workload configuration for HammerDB and sysbench.

TAF also includes MariaDB-specific scripts and SQL used for performance investigation and collection.

These can support:

- release comparison
- MDEV investigation
- scale testing
- Performance Schema collection
- status collection
- InnoDB statistics
- engine-independent statistics
- metadata-lock collection
- schema information
- file and table I/O information
- performance snapshots
- source-commit investigation

The source-commit builder currently included with TAF targets MariaDB and supports building selected MariaDB commits for testing through the normal TAF lifecycle.

### MySQL

MySQL is supported through the TAF database abstraction, properties system, SQL integration, and compatible workload clients.

MySQL properties are maintained under:

```text
properties/mysql/
```

MySQL tests use the same general TAF lifecycle as MariaDB while allowing database-specific configuration where MariaDB and MySQL differ.

This allows the workload methodology to remain consistent while using configuration appropriate for each database engine.

TAF can therefore be used to compare MariaDB and MySQL using the same workload, thread progression, execution duration, host, and general test methodology without requiring engine-specific configuration to be artificially identical.

### PostgreSQL

TAF includes PostgreSQL database integration.

PostgreSQL support was made possible through sponsorship from **Virtuozzo** and the contribution of **Lukas Oliva**, a Virtuozzo employee, who contributed the PostgreSQL database plugin to TAF through **PR #7**.

Their contribution is an important example of TAF's database-generic and open-source design working as intended. Support for another database engine was added through TAF's database integration layers without requiring the core framework to be redesigned.

TAF welcomes and encourages similar contributions from individuals and organizations interested in extending support for PostgreSQL or adding integration for additional database engines.

PostgreSQL properties are maintained under:

    properties/postgresql/

PostgreSQL uses the same general TAF architecture:

- database integration
- SQL support
- properties-driven configuration
- compatible test clients
- workload execution
- result collection
- reporting

Database-specific behavior remains within the database and SQL integration layers rather than being embedded directly into the TAF core.

The PostgreSQL contribution demonstrates one of the goals of TAF's architecture: database support does not have to come only from the core TAF project. Database developers, vendors, users, and other contributors can extend TAF with additional database-specific capabilities while continuing to use the common TAF testing, reporting, and performance investigation framework.

---

## HammerDB

TAF integrates HammerDB through:

```text
test_suites/hammerdb-tprocc.pm
test_suites/hammerdb-tproch.pm
```

HammerDB was created by Steve Shaw as an open-source database benchmarking platform and supports multiple relational database engines.

TAF currently integrates the following HammerDB workloads:

- TPROC-C
- TPROC-H

TAF uses HammerDB as the workload-generation component while TAF manages the surrounding test lifecycle, including database configuration, test setup, iterations, thread or user progression, result collection, reporting, and other configured TAF controls.

HammerDB-specific scripts used by TAF are maintained under:

```text
scripts/hammerdb/
```

As with other TAF test-suite integrations, HammerDB remains responsible for generating its workloads while TAF provides the surrounding automation and repeatable test framework.

This separation allows HammerDB's database workload capabilities to be combined with TAF features such as:

- properties-driven test configuration
- database lifecycle management
- multiple database installations
- release and configuration comparisons
- CPU monitoring and test-rest controls
- result collection and reporting
- historical result comparison and performance change detection

For HammerDB documentation and project information, see:

https://www.hammerdb.com/

---

## sysbench Lua and BMK-kit

TAF integrates sysbench Lua workloads through:

```text
test_suites/sysbench-lua.pm
```

sysbench is developed and maintained by Alexey Kopytov and is a scriptable, multi-threaded benchmark tool based on LuaJIT. It is widely used for database benchmarking and supports user-provided Lua workloads.

TAF uses sysbench as a workload-generation component while TAF manages the surrounding database and test lifecycle, including database setup, workload configuration, thread progression, iterations, result collection, reporting, profiling, and investigation controls.

For the sysbench project and documentation, see:

https://github.com/akopytov/sysbench

### BMK-kit Integration

The TAF sysbench Lua test suite provides TAF's regular sysbench workloads and can optionally extend those capabilities through integration with Dimitri Kravtchuk's BMK-kit.

BMK-kit was created by Dimitri Kravtchuk as a Sysbench-based benchmarking toolkit intended to make repeatable database workload execution easier and reduce errors caused by incorrect or missing workload options.

BMK support in TAF is additive. Enabling BMK does not replace the normal TAF sysbench Lua test cases. Instead, it makes additional BMK workloads and BMK-specific configuration options available through the existing TAF sysbench Lua test suite.

Additional BMK test cases exposed through TAF include:

```text
BMK_RW_UPDATE_RANGE
BMK_WO_UPDATE_RANGE
BMK_RW_UPDATE_INDEX_RANGE
BMK_RW_UPDATE_NON_INDEX_RANGE
BMK_RW_PS_UPDATE_RANGE
BMK_RW_PS_UPDATE_INDEX_RANGE
BMK_RW_PS_UPDATE_NON_INDEX_RANGE
CONNECT
```

BMK integration also provides additional options for applicable workloads, including secondary-index testing and configurable update-range behavior.

TAF uses the BMK-provided Sysbench executable, libraries, and Lua workload scripts while retaining control of the surrounding database and test lifecycle. TAF constructs and executes the required Sysbench commands directly, so the BMK shell-script execution layer is not required for TAF-managed tests.

BMK integration is properties-driven. Configuration includes the original BMK archive, unpacked installation directory, Sysbench executable, libraries, Lua workload directory, prepare threads, secondary-index behavior, update-range size, reconnect behavior, SSL options, character-set checking, and partition options.

Example:

```properties
sysbench_lua.use_bmk                   = true
sysbench_lua.bmk_archive               = external_tools/BMK-kit.tgz
sysbench_lua.bmk_install               = client_source/BMK/
sysbench_lua.bmk_exe                   = client_source/BMK/sysbench-1.1-mysql80-ssl111L-x64
sysbench_lua.bmk_libs                  = client_source/BMK/lib-ssl111L-x64
sysbench_lua.bmk_lua_scripts_dir       = client_source/BMK/sb_exec/lua
sysbench_lua.bmk_prepare_threads       = 8
sysbench_lua.bmk_by_sec_index          = 0
sysbench_lua.bmk_update_range_size     = 0
```

TAF preserves the original BMK-kit archive under:

```text
external_tools/BMK-kit.tgz
```

and uses the BMK components required by the TAF integration under:

```text
client_source/BMK/
```

This gives TAF access to the additional BMK workload capabilities while TAF continues to manage database initialization, configuration, workload execution, result collection, reporting, and the rest of the test lifecycle.

For BMK-kit documentation, workload descriptions, current options, and the original distribution, see:

http://dimitrik.free.fr/blog/posts/mysql-perf-bmk-kit.html

---

## Database Configuration

TAF supports embedding database configuration directly inside a user properties file.

Example:

```properties
[db_config_start]

[mysqld]
bind-address=127.0.0.1
max_connections=270
innodb_buffer_pool_size=90G

[db_config_end]
```

Database configuration resolution can include:

- command-line overrides
- inline database configuration
- referenced database configuration files

Keeping database configuration with the workload helps reduce configuration drift between tests.

The resolved database configuration is preserved with test information so that the configuration associated with a result remains available for later review.

Database-specific configuration is intentional. Equivalent MariaDB, MySQL, and PostgreSQL workloads may require different database configuration options even when the workload and test methodology remain the same.

---

## Autogenerated Test Case Properties

TAF generates a test-case properties file representing the effective configuration used for the run.

This can include:

- original user properties
- command-line overrides
- resolved database configuration
- workload settings
- test identification
- execution controls
- reporting settings
- profiling settings

The generated properties are preserved with the test results.

This allows a completed result to retain the configuration required to understand how the test was executed without depending only on the original working copy of the properties file.

---

## Test Case Tags

TAF supports free-form test-case tags.

From a properties file:

```properties
taf.test_case_tag=MDEV39272_SINGLE_SOCKET_SCALE
```

A test-case tag can describe the meaning or purpose of a run.

Examples:

```text
MDEV39272_SINGLE_SOCKET_SCALE
MDEV39497_BASELINE
MDEV39497_BINLOG_OFF
TPROCC_SCALE
MYSQL_UPDATE_KEY_SCALE
```

Test-case tags can be preserved with test metadata and used by result-management and comparison workflows.

---

## Warmup Workloads

TAF supports configurable warmup workloads before measured tests.

Example:

```properties
taf.include_warmup_iteration=true
taf.warmup_duration=90
taf.warmup_threads=128

sysbench_lua.warmup_test=POINT_SELECT
```

The warmup workload does not have to be the same workload used for the measured test.

This allows the database and dataset to be exercised before measurement while keeping warmup behavior explicitly defined as part of the test case.

---

## Test Setup and Database Preservation

TAF supports control over when workload setup occurs and whether a prepared database is preserved between measured iterations.

Example:

```properties
taf.test_setup_mode=once
taf.database_iteration_mode=preserve
```

This is useful for large datasets where rebuilding the database for every measured iteration is unnecessary or would change the intended test methodology.

---

## Database CPU Rest Monitoring

TAF includes database-process CPU monitoring for use between test phases.

Instead of relying only on fixed sleeps, TAF can monitor database process CPU consumption and wait until it reaches configured rest conditions.

Example:

```properties
taf.db_process_rest_enable=true
taf.db_process_rest_low=6
taf.db_process_rest_high=20
taf.db_process_rest_consecutive=10
taf.db_process_rest_max_attempts=200
taf.db_process_rest_interval=2
taf.db_process_rest_verbose=false
```

The CPU monitor can:

- sample CPU usage for the database process
- track consecutive rest samples
- reset the rest counter when CPU activity exceeds the configured threshold
- require multiple consecutive rest samples before continuing
- enforce a maximum number of sampling attempts
- detect when the database process disappears
- preserve timestamped CPU-monitor information with test results

Process CPU usage is not normalized to the number of CPUs. A multithreaded database process can therefore report CPU consumption greater than 100%.

CPU-rest monitoring is useful after write-heavy and highly concurrent workloads where database background work can continue after the workload client has completed.

---

## CPU Affinity

TAF supports database CPU-affinity configuration for tests requiring controlled CPU placement.

Example:

```properties
taf.db_cpu_affinity=0-23
```

CPU affinity can be used when testing against a restricted set of CPUs instead of allowing the database process to use all CPUs normally available on the host.

Leaving affinity unset allows the database to use the host CPU resources normally available to the process.

This allows both restricted-CPU investigations and full-host scale tests to be represented through properties.

---

## SQL Execution Hooks

TAF supports execution of SQL files at defined points in the test lifecycle.

Examples:

```properties
taf.exec_sql_file_before_test_setup=./scripts/sql/mariadb/mariadb_performance_schema_enable.sql
taf.exec_sql_file_before_run_iter=./scripts/sql/mariadb/mariadb_performance_schema_reset.sql
taf.exec_sql_file_after_run_iter=./scripts/sql/mariadb/mdev/mdev_performance_snapshot.sql
```

SQL hooks allow database-specific setup, collection, and investigation logic to remain outside the benchmark client itself.

They can be used for:

- enabling instrumentation
- resetting instrumentation
- collecting pre-test state
- collecting post-test state
- gathering database status
- collecting Performance Schema information
- taking investigation snapshots
- gathering schema information
- preserving database-specific diagnostics

Because SQL hooks are properties-driven, an investigation can change the information being collected without modifying the workload implementation.

SQL hooks also support TAF's database-generic approach. The lifecycle point remains part of the TAF framework, while the SQL executed at that point can be appropriate for MariaDB, MySQL, PostgreSQL, or another integrated database.

---
## Performance Investigation

TAF can be used as a performance investigation framework when a benchmark result requires more than a single test run.

Investigation workflows can include:

- testing multiple database releases
- comparing older and current database installations
- walking existing database installations
- testing multiple thread counts
- building selected source commits
- installing completed commit builds
- testing lists of source commits
- narrowing performance-change boundaries
- investigating merge histories
- executing SQL before and after workloads
- resetting instrumentation before measured runs
- collecting Performance Schema information
- collecting database status and statistics
- collecting schema and storage information
- gathering profiling data
- comparing result histories
- preserving configuration and investigation data for later analysis

This allows an investigation to move from observing a performance difference to locating where the behavior appeared while continuing to use the same workload definition and test controls.

TAF investigation properties can be kept with the issue or project being investigated, making the investigation itself repeatable rather than preserving only the final numbers.

---

## Source Commit Build and Test

TAF supports performance investigation against selected database source commits.

The commit-build workflow is designed around an external build script. TAF manages the investigation workflow, while the configured build script handles the database-specific source build and installation process.

A test case can specify source commits to build and test:

```properties
taf.commits=123abc,456def,789abc
```

Build configuration can include:

```properties
taf.database_source_directory=/home/user/mariadb_src/server
taf.build_packages_output_directory=/home/user/mariadb_builds
taf.commit_build_logs_directory=./logs
taf.commit_build_script=./scripts/build/MariaDBCommitBuilder.sh
```

TAF currently includes a MariaDB commit builder and uses this workflow for MariaDB performance investigations. Selected MariaDB commits can be built, installed, and then tested through the normal TAF installation and workload lifecycle.

The build interface itself is intended to remain database-generic. The configured build script is responsible for the database-specific source build process.

A database-specific build script could therefore be provided for MySQL or PostgreSQL that handles the source checkout, build, packaging or installation steps required by that database project.

The resulting builds could then participate in the same general TAF investigation workflow used for MariaDB:

1. select source commits for investigation
2. build selected commits using the configured database-specific build script
3. preserve build output and build logs
4. make completed builds available as TAF database installations
5. execute the same workload against each selected commit
6. compare performance across the source history
7. narrow the investigation to commits or merge boundaries where performance changes appear

This separates database-specific build mechanics from the TAF performance-investigation workflow.

MariaDB provides the current implementation, while the architecture allows equivalent commit-level investigation workflows to be developed for MySQL, PostgreSQL, or other database engines without redesigning the TAF core.

## Existing Database Install Walks

TAF can execute the same test case across multiple existing database installations.

Example:

```properties
taf.action=walk-installs-init-start-db-run-tests

taf.installs_to_walk=mariadb-11.4.13-linux-systemd-x86_64,mariadb-12.3.4-linux-systemd-x86_64
```

This is particularly useful for release-history and regression testing because the same workload and test controls can be applied while TAF changes the database installation being tested.

An installation walk can automate the repeated lifecycle of:

1. selecting a database installation
2. initializing the database
3. starting the database server
4. preparing the workload
5. executing the configured tests
6. collecting results
7. waiting for the database to reach the configured rest condition
8. moving to the next installation

Multiple TAF-managed database installations can coexist without replacing the system database installation.

Existing installation walks are useful both for normal release testing and for investigation work where a sequence of versions or source builds needs to be tested consistently.

---

## MariaDB Investigation SQL

TAF includes reusable MariaDB SQL collectors and investigation scripts.

Current investigation areas include:

- Performance Schema reset
- Performance Schema waits
- Performance Schema stages
- Performance Schema statements
- Performance Schema file I/O
- Performance Schema table I/O
- metadata locks
- session status
- database status
- InnoDB statistics
- engine-independent statistics
- schema indexes
- schema columns
- character-set and collation information
- storage information
- MDEV-oriented performance snapshots

These SQL components can be combined using TAF lifecycle hooks to create investigation-specific collections while leaving the benchmark workload unchanged.

The MariaDB collection library represents the most developed investigation SQL currently included with TAF. Equivalent database-specific collectors can be developed for other supported database engines using the same SQL hook architecture.

---

## Profiling

TAF includes a modular profiler plugin architecture.

Profiling can be controlled through properties such as:

```properties
taf.profiler_enabled=true
taf.profiler_lib=taf-perf
taf.profiler_start_delay=170
taf.profiler_duration=30
taf.profiler_ts_duration_unit=sec
taf.profiler_continuous=false
```

Profiler-specific options can also be supplied:

```properties
taf.profiler_opts=-g --call-graph dwarf -F 199 -aR
taf.profiler_generate_report=true
taf.profiler_generate_flamegraph=true
```

This allows profiling to be enabled for dedicated investigation runs after throughput behavior has first been established without profiling overhead.

Profiler implementations are maintained under:

```text
libs/profile_libs/
```

Additional profiling implementations can be integrated through the profiler plugin interface.

---

## Reporting

TAF supports modular result reporters.

Example:

```properties
taf.generate_report=true
taf.report_plugin=taf_res_raw_text.pm,text.pm,chart_and_test_info_results_tables_html.pm
```

Reporter implementations are maintained under:

```text
libs/reporter_libs/
```

TAF also includes result utilities under:

```text
scripts/
```

including:

```text
ResultsCompareRaw.pl
ResultsCompareTprochRaw.pl
ResultsReportRaw.pl
RenameResultsTestCaseTag.sh
```

This separates workload execution from result presentation and allows different reporting workflows to use the same underlying test results.

---
## TAF Results Backend, Web Frontend, and Performance Change Detection

TAF includes a Results Backend for preserving test results and metadata and for building a historical record of database performance.

The Results Backend extends TAF beyond individual benchmark runs and reports. Results from repeated test executions can be retained and compared over time, allowing TAF to establish baselines and automatically identify performance changes as new results are produced.

TAF records workload and test metadata with each result so that performance changes can be associated with the configuration that produced them. Workload identity is used to determine which results are directly comparable, while database major.minor versions maintain independent workload identities and baselines for individual database branches.

This makes it possible to use TAF as a continuously running Performance Change Detection system. Active database branches can be repeatedly built and tested using consistent workloads on the same test host, with new results evaluated against established baselines as the performance history grows.

Backend-related components are maintained under:

    libs/reporter_libs/backend/

### TAF Web Frontend

The TAF Results Backend is complemented by a web frontend developed by **Gerardo Fontes**.

**Gerardo Fontes**  
**Contact:** gerardo.fontes@gmail.com

Gerardo's work provides an interactive interface to the performance history stored in the TAF Results Backend and is an important part of making TAF practical as a production Performance Change Detection system.

The frontend provides facilities for browsing and searching historical test runs, examining individual results, working with baselines, and comparing performance results.

It also allows the accumulated performance history to be used for investigation outside normal automated baseline comparisons. Results from different database branches or other workload identities can be selected for manual comparison when an engineer wants to explore performance behavior beyond the normal baseline relationship.

Together, TAF test execution, the Results Backend, and the web frontend provide a continuous workflow:

    Database Branch / Build
            |
            v
    TAF Test Execution
            |
            v
    Benchmark Results + Test Metadata
            |
            v
    TAF Results Backend
            |
            +--> Historical Results
            |
            +--> Branch Baselines
            |
            +--> Automated Performance Change Detection
            |
            v
    TAF Web Frontend
            |
            +--> Run Browser and Search
            +--> Result Inspection
            +--> Baseline Comparisons
            +--> Manual / Forced Comparisons
            +--> Performance Investigation

Rather than producing only an isolated benchmark result, each production test contributes to a growing performance history.

That history can be used to detect changes automatically as new results arrive and can also be explored manually when a performance change or other interesting behavior requires further investigation.

The combination of TAF automation, the Results Backend, and Gerardo's web frontend provides the foundation for running TAF as a continuous database Performance Change Detection system.

## Test Suite Design Questionnaire

TAF includes a Test Suite Design Questionnaire to help contributors define how a new test client and workload should integrate with the framework.

The questionnaire covers test cases, properties, database schema and data loading, test lifecycle routines, result processing, client build and version information, execution controls, and reproducibility requirements.

See:

`help/TAF-PERL_Test_Suite_Design_Questionnaire.pdf`

---

## MariaDB Foundation

TAF is developed under the MariaDB Foundation as open-source database benchmarking, testing, and performance-investigation tooling.

While MariaDB currently has the deepest database-specific investigation integration, TAF is designed as a database-generic framework and currently supports MariaDB, MySQL, and PostgreSQL.

The framework is intended to provide reproducible database testing, consistent workload execution, performance investigation, reporting, and automated performance change detection while remaining extensible to additional database engines, workloads, profilers, collectors, and reporting systems.

For more information about the MariaDB Foundation:

https://mariadb.org/

---

## Copyright and License

TAF-Perl and associated source files are part of the Test Automation Framework (TAF).

Copyright (c) 2025-2026 MariaDB Foundation and Jonathan "jeb" Miller

Unless explicitly stated otherwise, TAF framework code, test suites, libraries, scripts, and documentation are released under the GNU General Public License, version 2 or later (GPLv2+).

This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation; version 2 or later.

This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

See the `LICENSE` file for the complete license terms.

Third-party software and components integrated with or distributed alongside TAF remain subject to their respective copyright and license terms.