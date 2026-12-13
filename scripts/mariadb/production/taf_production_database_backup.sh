#!/bin/bash
###############################################################################
# taf_production_database_backup.sh
# TAF Production Database Backup
#
# Created: December 2026
# Last Modified: December 2026
# Version: 1.0
#
# This file is part of the Test Automation Framework (TAF).
# Copyright (c) 2025-2026 MariaDB Foundation and Jonathan "jeb" Miller
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; version 2 or later of the License.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
# GNU General Public License for more details.
#
# PURPOSE:
#     Create, compress, validate, copy, and retain logical backups of a
#     production MariaDB database.
#
#     The database is dumped once to the first configured backup location.
#     The completed and validated backup is then copied to every additional
#     configured backup location.
#
#     Backup destinations may be located on local filesystems or mounted
#     storage.
#
#     This script is independent of any specific TAF production driver and may
#     be used by any production driver that requires database backups.
#
# CREDENTIAL SETUP:
#     mariadb-dump requires unattended access to the production database.
#     Database connection settings and credentials are read from the MariaDB
#     option file configured by DB_DEFAULTS_FILE.
#
#     An example option file is provided with TAF:
#
#         scripts/mariadb/production/
#         taf_production_database_backup.cnf.example
#
#     Copy the example to a private location:
#
#         cp taf_production_database_backup.cnf.example \
#            ~/.taf_production_backup.cnf
#
#     Update the connection settings and password, then restrict access:
#
#         chmod 600 ~/.taf_production_backup.cnf
#
#     The populated credentials file must not be committed to source control.
#
# BACKUP NAMING:
#     Completed backups use the database name and backup timestamp:
#
#         database_YYYY_MM_DD_HH_MM_SS.sql.gz
#
#     Example:
#
#         taf_backend_2026_12_09_14_30_00.sql.gz
#
# BACKUP LOCATIONS:
#     BACKUP_DIRS defines one or more backup locations.
#
#     The first location is the primary location where the database dump is
#     created. Every additional location receives a copy of the completed
#     primary backup.
#
#     BACKUP_REQUIRED_MOUNTS contains one entry corresponding to every entry in
#     BACKUP_DIRS. A non-empty entry identifies the filesystem mount that must
#     be active before the associated backup directory may be used.
#
#     Use an empty mount entry when no specific mount validation is required.
#
#     Example:
#
#         BACKUP_DIRS=(
#             "/home/user/database_backups"
#             "/data/database_backups"
#             "/mnt/backup-server/database_backups"
#         )
#
#         BACKUP_REQUIRED_MOUNTS=(
#             "/"
#             "/data"
#             "/mnt/backup-server"
#         )
#
#     This protects against writing to an underlying local directory when a
#     configured local or network filesystem is not mounted.
#
#     The primary backup directory is created when it does not exist, but only
#     after its configured mount requirement has been validated.
#
#     Additional backup directories must already exist. This provides another
#     safeguard against writing to an unintended local filesystem.
#
# SPACE CONTROL:
#     The primary backup filesystem must have at least
#     PRIMARY_MIN_FREE_SPACE_GB available before the dump begins.
#
#     After the compressed primary backup has been created, its exact size plus
#     a small safety margin is compared with the available space at every
#     additional destination before a copy is attempted.
#
#     A destination with insufficient space is logged and skipped. Remaining
#     destinations are still attempted.
#
# PARTIAL FILES:
#     Files ending in .partial are currently being created, copied, or have not
#     yet passed validation. A .partial file is never treated as a completed
#     backup.
#
#     Partial backup files older than STALE_PARTIAL_MINUTES are removed from
#     available and correctly mounted backup locations before a new backup is
#     created.
#
# RETENTION:
#     The newest BACKUP_RETENTION_COUNT completed backups are retained
#     independently in each configured backup location.
#
#     Retention applies only to completed database_TIMESTAMP.sql.gz files and
#     their checksum files.
#
# EXIT STATUS:
#     0  Primary backup and all configured copies completed successfully.
#     1  Primary backup creation or validation failed.
#     2  Primary backup succeeded, but one or more additional destinations
#        did not receive a valid backup copy.
###############################################################################

set -uo pipefail

#-------------------------------------------------------------------------------
# MariaDB Client Software
#-------------------------------------------------------------------------------

# Permanent MariaDB installation used to provide mariadb-dump.
# This installation must not be located in a directory subject to production
# artifact retention.
MARIADB_HOME="/path/to/permanent/mariadb-install"
MARIADB_DUMP="$MARIADB_HOME/bin/mariadb-dump"

#-------------------------------------------------------------------------------
# Production Database
#-------------------------------------------------------------------------------

# Protected MariaDB option file containing connection settings and credentials.
DB_DEFAULTS_FILE="/home/jeb/.taf_production_backup.cnf"

# Database to back up.
DB_NAME="taf_backend"

#-------------------------------------------------------------------------------
# Backup Storage
#-------------------------------------------------------------------------------

# Backup locations.
#
# The database dump is created in the first location. The completed backup is
# copied to every additional location.
BACKUP_DIRS=(
    "/path/on/primary/storage/taf_database_backups"
    "/path/on/secondary/storage/taf_database_backups"
)

# Expected filesystem mount for each corresponding backup location.
#
# Use an empty string when the location does not require mount validation.
# The number and order of entries must match BACKUP_DIRS.
BACKUP_REQUIRED_MOUNTS=(
    ""
    ""
)

# Minimum available space required on the primary backup filesystem before a
# new compressed database dump is created.
PRIMARY_MIN_FREE_SPACE_GB=10

# Number of completed backups retained in each configured backup location.
BACKUP_RETENTION_COUNT=8

# Additional space required beyond the exact compressed backup size when
# copying to another backup location.
COPY_SPACE_MARGIN_MB=100

# Remove incomplete backup files older than this many minutes.
STALE_PARTIAL_MINUTES=1440

#-------------------------------------------------------------------------------
# Logging
#-------------------------------------------------------------------------------

timestamp() {
    date '+%Y-%m-%d %H:%M:%S'
}

log() {
    echo "$(timestamp) : $*"
}

separator() {
    echo
    echo "============================================================================="
    echo "$*"
    echo "============================================================================="
}

#-------------------------------------------------------------------------------
# Command Validation
#-------------------------------------------------------------------------------

require_command() {
    local command_name="$1"

    if ! command -v "$command_name" >/dev/null 2>&1; then
        log "ERROR: Required command was not found: $command_name"
        exit 1
    fi
}

#-------------------------------------------------------------------------------
# Mount Validation
#-------------------------------------------------------------------------------

required_mount_is_active() {
    local backup_dir="$1"
    local required_mount="$2"
    local actual_mount

    if [ -z "$required_mount" ]; then
        return 0
    fi

    if [ ! -e "$required_mount" ]; then
        log "ERROR: Required backup mount path does not exist:"
        log "ERROR: $required_mount"
        return 1
    fi

    actual_mount="$(
        findmnt \
            --noheadings \
            --raw \
            --target "$required_mount" \
            --output TARGET 2>/dev/null
    )"

    if [ -z "$actual_mount" ]; then
        log "ERROR: Unable to determine active filesystem mount."
        log "ERROR: Required mount: $required_mount"
        log "ERROR: Backup directory: $backup_dir"
        return 1
    fi

    if [ "$actual_mount" != "$required_mount" ]; then
        log "ERROR: Required backup filesystem is not mounted."
        log "ERROR: Required mount: $required_mount"
        log "ERROR: Active mount:   $actual_mount"
        log "ERROR: Backup directory: $backup_dir"
        return 1
    fi

    return 0
}

#-------------------------------------------------------------------------------
# Backup Directory Validation
#-------------------------------------------------------------------------------

validate_backup_directories() {
    local backup_dir
    local backup_index
    local required_mount

    if [ "${#BACKUP_DIRS[@]}" -eq 0 ]; then
        log "ERROR: At least one backup directory must be configured."
        exit 1
    fi

    if [ "${#BACKUP_REQUIRED_MOUNTS[@]}" -ne "${#BACKUP_DIRS[@]}" ]; then
        log "ERROR: BACKUP_REQUIRED_MOUNTS must contain one entry for every"
        log "ERROR: configured BACKUP_DIRS entry."
        log "ERROR: Backup directories: ${#BACKUP_DIRS[@]}"
        log "ERROR: Mount entries:      ${#BACKUP_REQUIRED_MOUNTS[@]}"
        exit 1
    fi

    required_mount="${BACKUP_REQUIRED_MOUNTS[0]}"

    if ! required_mount_is_active "${BACKUP_DIRS[0]}" "$required_mount"; then
        log "ERROR: Primary backup mount validation failed."
        exit 1
    fi

    # The primary location may be created after its configured mount
    # requirement has been validated.
    if ! mkdir -p "${BACKUP_DIRS[0]}"; then
        log "ERROR: Unable to create primary backup directory:"
        log "ERROR: ${BACKUP_DIRS[0]}"
        exit 1
    fi

    if [ ! -w "${BACKUP_DIRS[0]}" ]; then
        log "ERROR: Primary backup directory is not writable:"
        log "ERROR: ${BACKUP_DIRS[0]}"
        exit 1
    fi

    # Additional locations must already exist. Do not create them because a
    # configured mount may be missing.
    for ((backup_index = 1;
          backup_index < ${#BACKUP_DIRS[@]};
          backup_index++)); do

        backup_dir="${BACKUP_DIRS[$backup_index]}"
        required_mount="${BACKUP_REQUIRED_MOUNTS[$backup_index]}"

        if ! required_mount_is_active "$backup_dir" "$required_mount"; then
            log "WARNING: Additional backup mount validation failed:"
            log "WARNING: $backup_dir"
            continue
        fi

        if [ ! -d "$backup_dir" ]; then
            log "WARNING: Additional backup directory does not exist:"
            log "WARNING: $backup_dir"
            continue
        fi

        if [ ! -w "$backup_dir" ]; then
            log "WARNING: Additional backup directory is not writable:"
            log "WARNING: $backup_dir"
        fi
    done
}

#-------------------------------------------------------------------------------
# Environment Validation
#-------------------------------------------------------------------------------

validate_environment() {
    require_command awk
    require_command cp
    require_command cut
    require_command date
    require_command df
    require_command find
    require_command findmnt
    require_command gzip
    require_command mkdir
    require_command mv
    require_command rm
    require_command sha256sum
    require_command sort
    require_command stat

    if [ ! -x "$MARIADB_DUMP" ]; then
        log "ERROR: mariadb-dump is not executable: $MARIADB_DUMP"
        exit 1
    fi

    if [ ! -f "$DB_DEFAULTS_FILE" ]; then
        log "ERROR: Database credentials file does not exist:"
        log "ERROR: $DB_DEFAULTS_FILE"
        exit 1
    fi

    if [ ! -r "$DB_DEFAULTS_FILE" ]; then
        log "ERROR: Database credentials file is not readable:"
        log "ERROR: $DB_DEFAULTS_FILE"
        exit 1
    fi

    if [ -z "$DB_NAME" ]; then
        log "ERROR: DB_NAME must not be empty."
        exit 1
    fi

    if ! [[ "$PRIMARY_MIN_FREE_SPACE_GB" =~ ^[0-9]+$ ]]; then
        log "ERROR: PRIMARY_MIN_FREE_SPACE_GB must be a non-negative integer."
        log "ERROR: Current value: $PRIMARY_MIN_FREE_SPACE_GB"
        exit 1
    fi

    if ! [[ "$BACKUP_RETENTION_COUNT" =~ ^[1-9][0-9]*$ ]]; then
        log "ERROR: BACKUP_RETENTION_COUNT must be greater than zero."
        log "ERROR: Current value: $BACKUP_RETENTION_COUNT"
        exit 1
    fi

    if ! [[ "$COPY_SPACE_MARGIN_MB" =~ ^[0-9]+$ ]]; then
        log "ERROR: COPY_SPACE_MARGIN_MB must be a non-negative integer."
        log "ERROR: Current value: $COPY_SPACE_MARGIN_MB"
        exit 1
    fi

    if ! [[ "$STALE_PARTIAL_MINUTES" =~ ^[0-9]+$ ]]; then
        log "ERROR: STALE_PARTIAL_MINUTES must be a non-negative integer."
        log "ERROR: Current value: $STALE_PARTIAL_MINUTES"
        exit 1
    fi

    validate_backup_directories
}

#-------------------------------------------------------------------------------
# Filesystem Space
#-------------------------------------------------------------------------------

get_available_bytes() {
    local backup_dir="$1"

    df -B1 --output=avail "$backup_dir" 2>/dev/null |
        awk 'NR == 2 { gsub(/[[:space:]]/, "", $0); print $0 }'
}

check_primary_free_space() {
    local primary_dir="$1"
    local available_bytes
    local required_bytes
    local available_gb

    available_bytes="$(get_available_bytes "$primary_dir")"
    required_bytes=$((PRIMARY_MIN_FREE_SPACE_GB * 1024 * 1024 * 1024))

    if ! [[ "$available_bytes" =~ ^[0-9]+$ ]]; then
        log "ERROR: Unable to determine available primary backup space."
        log "ERROR: Primary directory: $primary_dir"
        return 1
    fi

    available_gb=$((available_bytes / 1024 / 1024 / 1024))

    log "Primary backup directory: $primary_dir"
    log "Primary available space:  ${available_gb} GiB"
    log "Primary required space:   ${PRIMARY_MIN_FREE_SPACE_GB} GiB"

    if [ "$available_bytes" -lt "$required_bytes" ]; then
        log "ERROR: Insufficient space to create primary database backup."
        return 1
    fi

    return 0
}

destination_has_space() {
    local backup_dir="$1"
    local backup_size="$2"
    local available_bytes
    local required_bytes
    local margin_bytes

    available_bytes="$(get_available_bytes "$backup_dir")"
    margin_bytes=$((COPY_SPACE_MARGIN_MB * 1024 * 1024))
    required_bytes=$((backup_size + margin_bytes))

    if ! [[ "$available_bytes" =~ ^[0-9]+$ ]]; then
        log "ERROR: Unable to determine available backup space."
        log "ERROR: Backup directory: $backup_dir"
        return 1
    fi

    log "Copy destination:     $backup_dir"
    log "Available bytes:      $available_bytes"
    log "Backup size:          $backup_size"
    log "Required with margin: $required_bytes"

    if [ "$available_bytes" -lt "$required_bytes" ]; then
        log "ERROR: Insufficient space for backup copy: $backup_dir"
        return 1
    fi

    return 0
}

#-------------------------------------------------------------------------------
# Partial Backup Cleanup
#-------------------------------------------------------------------------------

cleanup_stale_partial_backups() {
    local backup_dir
    local backup_index
    local partial_file
    local required_mount

    separator "CLEANING STALE PARTIAL BACKUPS"

    log "Partial retention minutes: $STALE_PARTIAL_MINUTES"

    for ((backup_index = 0;
          backup_index < ${#BACKUP_DIRS[@]};
          backup_index++)); do

        backup_dir="${BACKUP_DIRS[$backup_index]}"
        required_mount="${BACKUP_REQUIRED_MOUNTS[$backup_index]}"

        if ! required_mount_is_active "$backup_dir" "$required_mount"; then
            log "WARNING: Skipping partial cleanup for unavailable mount:"
            log "WARNING: $backup_dir"
            continue
        fi

        if [ ! -d "$backup_dir" ]; then
            log "WARNING: Skipping partial cleanup for missing directory:"
            log "WARNING: $backup_dir"
            continue
        fi

        while IFS= read -r -d '' partial_file; do
            log "Removing stale partial backup: $partial_file"

            if ! rm -f -- "$partial_file"; then
                log "WARNING: Unable to remove stale partial backup:"
                log "WARNING: $partial_file"
            fi
        done < <(
            find "$backup_dir" \
                -maxdepth 1 \
                -type f \
                -name "${DB_NAME}_*.sql.gz.partial" \
                -mmin +"$STALE_PARTIAL_MINUTES" \
                -print0
        )
    done
}

#-------------------------------------------------------------------------------
# Backup Retention
#-------------------------------------------------------------------------------

run_backup_retention() {
    local backup_dir="$1"
    local backup_file
    local backup_count=0

    if [ ! -d "$backup_dir" ]; then
        log "WARNING: Backup retention directory does not exist: $backup_dir"
        return 1
    fi

    while IFS= read -r backup_file; do
        backup_count=$((backup_count + 1))

        if [ "$backup_count" -le "$BACKUP_RETENTION_COUNT" ]; then
            continue
        fi

        log "Removing expired backup: $backup_file"

        if ! rm -f -- "$backup_file" "$backup_file.sha256"; then
            log "WARNING: Unable to remove expired backup: $backup_file"
        fi
    done < <(
        find "$backup_dir" \
            -maxdepth 1 \
            -type f \
            -name "${DB_NAME}_*.sql.gz" \
            -printf '%T@ %p\n' |
            sort -nr |
            cut -d' ' -f2-
    )

    return 0
}

#-------------------------------------------------------------------------------
# Create Primary Backup
#-------------------------------------------------------------------------------

create_primary_backup() {
    local primary_dir="$1"
    local primary_backup="$2"
    local primary_partial="$3"
    local primary_checksum="$4"
    local backup_name="$5"

    rm -f -- "$primary_partial"

    log "Creating compressed database dump."
    log "Partial backup: $primary_partial"

    if ! "$MARIADB_DUMP" \
        --defaults-extra-file="$DB_DEFAULTS_FILE" \
        --single-transaction \
        --routines \
        --triggers \
        --events \
        --databases "$DB_NAME" \
        | gzip > "$primary_partial"; then

        log "ERROR: Database dump or compression failed."
        rm -f -- "$primary_partial"
        return 1
    fi

    log "Validating compressed primary backup."

    if ! gzip -t "$primary_partial"; then
        log "ERROR: Primary compressed backup failed validation."
        rm -f -- "$primary_partial"
        return 1
    fi

    if ! mv -- "$primary_partial" "$primary_backup"; then
        log "ERROR: Unable to finalize primary backup."
        rm -f -- "$primary_partial"
        return 1
    fi

    if ! (
        cd "$primary_dir" &&
            sha256sum "$backup_name" > "$backup_name.sha256"
    ); then
        log "ERROR: Unable to create primary backup checksum."
        rm -f -- "$primary_backup" "$primary_checksum"
        return 1
    fi

    if [ ! -f "$primary_checksum" ]; then
        log "ERROR: Primary checksum file was not created."
        rm -f -- "$primary_backup" "$primary_checksum"
        return 1
    fi

    log "Primary backup completed: $primary_backup"

    return 0
}

#-------------------------------------------------------------------------------
# Copy Backup
#-------------------------------------------------------------------------------

copy_backup_to_destination() {
    local primary_backup="$1"
    local primary_checksum="$2"
    local backup_name="$3"
    local backup_size="$4"
    local destination_dir="$5"
    local required_mount="$6"

    local destination_backup
    local destination_partial
    local destination_checksum
    local primary_hash
    local destination_hash

    destination_backup="$destination_dir/$backup_name"
    destination_partial="$destination_backup.partial"
    destination_checksum="$destination_backup.sha256"

    if ! required_mount_is_active "$destination_dir" "$required_mount"; then
        log "ERROR: Required destination mount is unavailable."
        log "ERROR: Destination: $destination_dir"
        return 1
    fi

    if [ ! -d "$destination_dir" ]; then
        log "ERROR: Backup destination does not exist: $destination_dir"
        return 1
    fi

    if [ ! -w "$destination_dir" ]; then
        log "ERROR: Backup destination is not writable: $destination_dir"
        return 1
    fi

    if ! destination_has_space "$destination_dir" "$backup_size"; then
        return 1
    fi

    rm -f -- "$destination_partial"

    log "Copying backup to destination: $destination_dir"

    if ! cp -- "$primary_backup" "$destination_partial"; then
        log "ERROR: Unable to copy backup to destination: $destination_dir"
        rm -f -- "$destination_partial"
        return 1
    fi

    log "Validating compressed destination backup."

    if ! gzip -t "$destination_partial"; then
        log "ERROR: Destination compressed backup failed validation."
        log "ERROR: Destination: $destination_dir"
        rm -f -- "$destination_partial"
        return 1
    fi

    primary_hash="$(sha256sum "$primary_backup" | awk '{print $1}')"
    destination_hash="$(sha256sum "$destination_partial" | awk '{print $1}')"

    if [ -z "$primary_hash" ] || [ -z "$destination_hash" ]; then
        log "ERROR: Unable to calculate destination backup checksum."
        rm -f -- "$destination_partial"
        return 1
    fi

    if [ "$primary_hash" != "$destination_hash" ]; then
        log "ERROR: Destination backup checksum does not match primary."
        log "ERROR: Destination: $destination_dir"
        rm -f -- "$destination_partial"
        return 1
    fi

    if ! mv -- "$destination_partial" "$destination_backup"; then
        log "ERROR: Unable to finalize destination backup."
        rm -f -- "$destination_partial"
        return 1
    fi

    if ! cp -- "$primary_checksum" "$destination_checksum"; then
        log "ERROR: Unable to copy checksum to destination."
        log "ERROR: Destination: $destination_dir"
        rm -f -- "$destination_backup" "$destination_checksum"
        return 1
    fi

    log "Backup copy completed: $destination_backup"

    return 0
}

#-------------------------------------------------------------------------------
# Main
#-------------------------------------------------------------------------------

validate_environment

PRIMARY_BACKUP_DIR="${BACKUP_DIRS[0]}"

BACKUP_TIMESTAMP="$(date '+%Y_%m_%d_%H_%M_%S')"
BACKUP_NAME="${DB_NAME}_${BACKUP_TIMESTAMP}.sql.gz"

PRIMARY_BACKUP="$PRIMARY_BACKUP_DIR/$BACKUP_NAME"
PRIMARY_PARTIAL="$PRIMARY_BACKUP.partial"
PRIMARY_CHECKSUM="$PRIMARY_BACKUP.sha256"

separator "TAF PRODUCTION DATABASE BACKUP"

log "Database:            $DB_NAME"
log "MariaDB dump:        $MARIADB_DUMP"
log "Credentials file:    $DB_DEFAULTS_FILE"
log "Primary directory:   $PRIMARY_BACKUP_DIR"
log "Backup destinations: ${#BACKUP_DIRS[@]}"
log "Retention count:     $BACKUP_RETENTION_COUNT"

cleanup_stale_partial_backups

if ! check_primary_free_space "$PRIMARY_BACKUP_DIR"; then
    exit 1
fi

if ! create_primary_backup \
    "$PRIMARY_BACKUP_DIR" \
    "$PRIMARY_BACKUP" \
    "$PRIMARY_PARTIAL" \
    "$PRIMARY_CHECKSUM" \
    "$BACKUP_NAME"; then

    exit 1
fi

PRIMARY_BACKUP_SIZE="$(stat -c '%s' "$PRIMARY_BACKUP")"

if ! [[ "$PRIMARY_BACKUP_SIZE" =~ ^[0-9]+$ ]]; then
    log "ERROR: Unable to determine primary backup size."
    log "ERROR: Primary backup: $PRIMARY_BACKUP"
    exit 1
fi

log "Primary backup size: $PRIMARY_BACKUP_SIZE bytes"

COPY_FAILURES=0
SUCCESSFUL_LOCATIONS=1

for ((backup_index = 1;
      backup_index < ${#BACKUP_DIRS[@]};
      backup_index++)); do

    backup_dir="${BACKUP_DIRS[$backup_index]}"
    required_mount="${BACKUP_REQUIRED_MOUNTS[$backup_index]}"

    if copy_backup_to_destination \
        "$PRIMARY_BACKUP" \
        "$PRIMARY_CHECKSUM" \
        "$BACKUP_NAME" \
        "$PRIMARY_BACKUP_SIZE" \
        "$backup_dir" \
        "$required_mount"; then

        SUCCESSFUL_LOCATIONS=$((SUCCESSFUL_LOCATIONS + 1))
    else
        COPY_FAILURES=$((COPY_FAILURES + 1))
    fi
done

log "Running backup retention."

for ((backup_index = 0;
      backup_index < ${#BACKUP_DIRS[@]};
      backup_index++)); do

    backup_dir="${BACKUP_DIRS[$backup_index]}"
    required_mount="${BACKUP_REQUIRED_MOUNTS[$backup_index]}"

    if ! required_mount_is_active "$backup_dir" "$required_mount"; then
        log "WARNING: Skipping retention for unavailable mount:"
        log "WARNING: $backup_dir"
        continue
    fi

    if [ -d "$backup_dir" ]; then
        run_backup_retention "$backup_dir"
    fi
done

log "Successful backup locations: $SUCCESSFUL_LOCATIONS"
log "Failed backup locations:     $COPY_FAILURES"

if [ "$COPY_FAILURES" -ne 0 ]; then
    log "ERROR: One or more backup destinations did not receive a valid copy."
    exit 2
fi

log "Production database backup completed successfully."

exit 0