# TAF Source Build Scripts

This directory contains source-build scripts used by `TAF::BuildCommit`.

TAF is intentionally database agnostic.

TAF does not need to know how MariaDB, MySQL, PostgreSQL, or another database is configured, compiled, installed into a staging directory, or packaged.

Instead, each database supplies a builder that implements the TAF source-build contract.

The basic design is:

```text
TAF
 |
 +-- commit
 +-- source directory
 +-- build output directory
 +-- build log
 |
 v
Configured Database Builder
 |
 +-- checkout source revision
 +-- configure
 +-- build
 +-- install
 +-- package
 |
 v
TAF_BUILD_INSTALL_PATH:<absolute-package-path>
 |
 v
TAF
 |
 +-- Install
 +-- Initialize
 +-- Start
 +-- Run Tests
```

This keeps database-specific build knowledge outside the TAF core framework.

---

# Builder Contract

`TAF::BuildCommit` invokes the configured builder with four arguments:

```text
<builder> \
    <commit> \
    <builds-dir> \
    <source-dir> \
    <log-file>
```

## Argument 1: Commit

The source revision to build.

The interpretation of the revision belongs to the builder and source-control system.

For a Git-based builder this may be:

```text
commit hash
tag
branch
other valid Git revision
```

TAF passes this value to the builder without interpreting it.

---

## Argument 2: Builds Directory

Directory where the external builder may place:

- Build trees
- Temporary installation trees
- Final install packages

TAF resolves the configured path before invoking the builder.

The database-specific builder determines the internal naming and layout of its artifacts.

---

## Argument 3: Source Directory

Existing source tree used by the builder.

TAF does not clone or populate this directory.

Source acquisition, checkout, revision validation, submodules, and other source-control-specific behavior belong to the external builder.

---

## Argument 4: Build Log

Path to the log for this commit build.

TAF supplies a separate log path for every commit.

A typical name is:

```text
build-<commit>.log
```

The builder should preserve the information needed to diagnose configuration, compilation, installation, or packaging failures.

---

# Output Contract

A successful builder must produce an installable package and return exactly one machine-readable result to TAF:

```text
TAF_BUILD_INSTALL_PATH:<absolute-package-path>
```

Example:

```text
TAF_BUILD_INSTALL_PATH:/shared/builds/database-123abc.tar.gz
```

`TAF::BuildCommit` searches specifically for this marker.

The returned path must identify an install package that:

- Uses an absolute path.
- Exists.
- Is a regular file.
- Is non-empty.
- Is readable.

When validation succeeds, TAF places the package into:

```text
db_software_install_packages
```

and continues through the existing software installation lifecycle.

---

# Exit Status

Builders must return:

```text
0
```

for a successful build.

Any nonzero exit status indicates failure.

If the builder fails, TAF does not continue into the database installation lifecycle for that commit.

---

# Logging

Builders should keep normal build output separate from the machine-readable result.

The recommended model is:

```text
Human-readable build output
        |
        +--> terminal
        |
        +--> commit-specific log


TAF_BUILD_INSTALL_PATH:<package>
        |
        +--> stdout consumed by TAF::BuildCommit
```

The exact implementation may differ between builders.

The important contract is that TAF can reliably identify:

```text
TAF_BUILD_INSTALL_PATH:
```

without having to understand database-specific build output.

---

# Why Builders Are External

Database build systems differ significantly.

A builder may need to understand:

- CMake
- configure
- make
- ninja
- source layout
- dependency discovery
- plugins
- optional storage engines
- library versions
- historical build compatibility
- packaging requirements

That knowledge does not belong in `TAF::BuildCommit`.

`TAF::BuildCommit` only needs to understand:

```text
commit
source directory
build directory
build log
builder executable
TAF_BUILD_INSTALL_PATH
```

The configured builder owns everything between receiving those inputs and returning the install package.

This makes it possible to add another source-build implementation without changing the core TAF build lifecycle.

---

# Current Builders

## MariaDB

### `MariaDBCommitBuilderTAF.sh`

Status:

```text
Implemented
```

The MariaDB builder:

1. Validates its arguments.
2. Validates required build tools.
3. Validates the MariaDB source repository.
4. Fetches current Git history.
5. Checks out the requested source revision.
6. Creates an isolated build directory.
7. Configures MariaDB using CMake.
8. Builds MariaDB.
9. Installs into a commit-specific staging directory.
10. Packages the completed installation.
11. Preserves the complete build output in the supplied log.
12. Returns the package path using `TAF_BUILD_INSTALL_PATH:`.

---

# MariaDB Builder Usage

TAF normally invokes the builder automatically.

The builder can also be executed directly:

```bash
./MariaDBCommitBuilderTAF.sh \
    <commit> \
    <builds-directory> \
    <source-directory> \
    <log-file>
```

Example:

```bash
./MariaDBCommitBuilderTAF.sh \
    db94f391be4e986be358be1e8e60c94758cc78ba \
    /shared/mariadb_builds \
    /shared/mariadb_src/server \
    /path/to/logs/build-db94f391be4e986be358be1e8e60c94758cc78ba.log
```

On success, the machine-readable result is:

```text
TAF_BUILD_INSTALL_PATH:/shared/mariadb_builds/mariadb-db94f391be4e986be358be1e8e60c94758cc78ba.tar.gz
```

---

# MariaDB Build Artifacts

For a source revision such as:

```text
db94f391
```

the MariaDB builder uses commit-specific artifacts similar to:

```text
build-db94f391/
install-db94f391/
mariadb-db94f391.tar.gz
```

Existing artifacts using the same commit identifier are replaced before rebuilding.

This prevents stale build output from being mistaken for the current build.

---

# MariaDB Build Logging

Each MariaDB commit gets its own build log.

Example:

```text
logs/build-db94f391be4e986be358be1e8e60c94758cc78ba.log
```

Normal stdout and stderr from the builder are combined into this log while also remaining visible during the build.

The machine-readable result remains separate:

```text
TAF_BUILD_INSTALL_PATH:<absolute-package-path>
```

The commit-specific build log should be the first place to look when:

- CMake fails.
- Compilation fails.
- Installation fails.
- Packaging fails.
- A required build command is unavailable.
- TAF reports that the builder failed.
- TAF reports that no `TAF_BUILD_INSTALL_PATH` was returned.

---

# MariaDB Default CMake Configuration

The MariaDB builder deliberately begins with a relatively small build configuration:

```bash
cmake "$SRC_DIR" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$INSTALL_DIR" \
    -DWITH_SSL=system \
    -DWITH_ZLIB=system \
    -DWITH_PCRE=system \
    -DWITH_UNIT_TESTS=OFF
```

Historical MariaDB commits may not build successfully with exactly the same modern configuration.

The builder therefore contains historical build compatibility notes near the end of the script.

These compatibility settings are intentionally **not enabled automatically**.

When investigating a historical commit:

> Add only the minimum compatibility changes required to produce a valid and comparable build.

---

# MariaDB Historical Build Compatibility

Building across many years of MariaDB source history has exposed compatibility problems involving:

- Build configuration
- Installation layout
- SSL
- jemalloc
- Client libraries
- PCRE
- PAM
- Optional plugins
- Storage engines
- RocksDB / MyRocks
- ABI checks
- CMake versions

Previously useful compatibility options are documented below.

They should be treated as troubleshooting tools rather than default build configuration.

---

## Build and Installation Layout

Historical source may require:

```text
-DBUILD_CONFIG=mysql_release
-DINSTALL_LAYOUT=STANDALONE
```

Consider these when the source expects an older predefined build configuration or produces an unexpected installation layout.

---

## SSL

Historical builds may require:

```text
-DWITH_SSL=bundled
```

instead of:

```text
-DWITH_SSL=system
```

Consider this when:

- CMake cannot use the host SSL libraries.
- Historical source expects an older SSL API.
- Compilation fails against newer system SSL libraries.

### Performance consideration

SSL implementation can potentially influence performance.

If SSL behavior is part of the workload, keep the build configuration equivalent whenever possible.

---

## jemalloc

Historical source may require:

```text
-DWITH_JEMALLOC=OFF
```

Consider this when jemalloc detection or compilation prevents the historical source from building.

### Performance consideration

Allocator choice can affect database performance.

If allocator configuration differs between the good and bad builds, record the difference as part of the investigation.

---

## Client Library Compatibility

Historical source may require:

```text
-DDISABLE_LIBMYSQLCLIENT_SYMBOL_VERSIONING=TRUE
-DWITH_MARIADB_CLIENT=ON
```

Consider these when client library generation or symbol versioning prevents the build from completing.

---

## PCRE

Historical source revisions have required different PCRE configurations.

Possible settings include:

```text
-DWITH_PCRE=bundled
```

or:

```text
-DWITH_PCRE=system
```

These are alternatives.

Do not specify both.

Consider changing PCRE configuration when:

- PCRE detection fails.
- The host PCRE implementation is incompatible with the source.
- The historical source expects bundled PCRE.
- Bundled PCRE does not build correctly on the current host.

---

## Plugin Reduction

Historical builds may use:

```text
-DWITH_ALL=OFF
```

when unrelated optional components prevent a useful historical server revision from compiling.

Prefer disabling the specific failing component when possible.

---

## PAM Authentication

Historical source revisions have used different CMake controls for PAM.

Previously encountered options include:

```text
-DWITH_AUTH_PAM=NO
-DWITH_AUTH_PAM_V1=NO
-DPLUGIN_AUTH_PAM=NO
-DPLUGIN_AUTH_PAM_V1=NO
```

Use the option appropriate for the source revision being investigated.

---

## Optional Plugins and Storage Engines

Historical build problems have involved optional components such as:

```text
-DPLUGIN_DUCKDB=NO
-DPLUGIN_TOKUDB=NO
-DPLUGIN_MROONGA=NO
```

Disable an optional component only when:

- It prevents the build from completing.
- The component is unrelated to the performance workload being investigated.

---

## RocksDB / MyRocks

MariaDB source history has used different CMake options for RocksDB and MyRocks.

Previously encountered options include:

```text
-DPLUGIN_ROCKSDB=NO
-DWITH_ROCKSDB=OFF
-DWITHOUT_ROCKSDB=1
-DWITHOUT_MYROCKS=1
-DWITH_MYROCKS=OFF
```

Different source revisions may recognize different options.

Do not blindly pass every variation.

Determine which option applies to the source revision being built.

---

## ABI Checks

Historical builds may require:

```text
-DIGNORE_ABI_CHECK=ON
```

Use this only after understanding why the ABI validation failed.

Bypassing an ABI test should be a deliberate compatibility decision rather than default behavior.

---

## Unit Tests

The MariaDB commit builder currently uses:

```text
-DWITH_UNIT_TESTS=OFF
```

The builder's purpose is to produce a server installation for TAF performance testing.

Unit-test binaries are therefore not normally required for this workflow.

---

## CMake Executable

Some build environments may provide:

```text
cmake3
```

instead of:

```text
cmake
```

The current MariaDB builder uses:

```text
cmake
```

The executable may need to be adjusted for a host where CMake is installed under another name.

---

# When a Historical MariaDB Commit Fails

Do not immediately enable every known compatibility option.

Start with:

```text
logs/build-<commit>.log
```

Then:

1. Identify the configuration or compilation error.
2. Determine which component caused the failure.
3. Check the compatibility notes above.
4. Add only the minimum workaround required.
5. Retry the same source revision.
6. Record the workaround and affected source range when known.
7. Consider whether the workaround could influence benchmark comparability.

The objective is not simply:

```text
Make the historical commit compile.
```

The objective is:

```text
Make the historical commit compile while changing as little as possible
about the software being measured.
```

---

# Performance Comparison Considerations

Build differences can themselves affect benchmark results.

Before comparing two source revisions, consider whether the builds differ in:

- Build type
- Compiler
- Compiler options
- SSL implementation
- Memory allocator
- PCRE implementation
- Enabled plugins
- Storage engines
- Client library configuration
- Linked system libraries
- Compatibility options

Apply equivalent build configuration to both sides wherever possible.

When equivalent configuration is impossible, document the difference as part of the performance investigation.

---

# MySQL

## Builder Status

```text
To be added.
```

A future MySQL builder should implement the same TAF builder contract:

```text
<builder> \
    <commit> \
    <builds-dir> \
    <source-dir> \
    <log-file>
```

Successful completion must return:

```text
TAF_BUILD_INSTALL_PATH:<absolute-package-path>
```

MySQL-specific build configuration, compatibility handling, dependencies, and packaging should remain inside the MySQL builder rather than being added to `TAF::BuildCommit`.

When a MySQL builder is added, document here:

- Builder script name
- Build system
- Required dependencies
- Default build options
- Generated artifact layout
- Logging behavior
- Historical compatibility issues
- Performance comparison concerns

---

# PostgreSQL

## Builder Status

```text
To be added.
```

A future PostgreSQL builder should implement the same TAF builder contract:

```text
<builder> \
    <commit> \
    <builds-dir> \
    <source-dir> \
    <log-file>
```

Successful completion must return:

```text
TAF_BUILD_INSTALL_PATH:<absolute-package-path>
```

PostgreSQL-specific source configuration, build commands, dependencies, installation layout, and packaging should remain inside the PostgreSQL builder.

`TAF::BuildCommit` should not require PostgreSQL-specific logic.

When a PostgreSQL builder is added, document here:

- Builder script name
- Build system
- Required dependencies
- Default build options
- Generated artifact layout
- Logging behavior
- Historical compatibility issues
- Performance comparison concerns

---

# Adding Another Database Builder

A new database builder does not need to duplicate the MariaDB implementation.

It only needs to honor the TAF contract.

The builder must:

1. Accept the four required arguments.
2. Build exactly one requested source revision.
3. Preserve useful build diagnostics.
4. Produce an installable software package.
5. Return an absolute package path using:

```text
TAF_BUILD_INSTALL_PATH:<absolute-package-path>
```

6. Return zero on success.
7. Return nonzero on failure.

Everything else is database-specific and belongs to the builder.

---

# Design Principle

The source-build subsystem follows one simple rule:

> TAF owns the lifecycle. The configured builder owns the build.

TAF should not care whether the external builder uses:

```text
CMake
configure
make
ninja
another build system
```

and it should not care whether the software being built is:

```text
MariaDB
MySQL
PostgreSQL
another database
```

As long as the builder accepts the contract and returns a valid install package, TAF can continue through its normal:

```text
Build
  |
  v
Install
  |
  v
Initialize
  |
  v
Start
  |
  v
Test
```

lifecycle.

That separation keeps new builders easy to add without turning TAF core into a collection of database-specific build rules.