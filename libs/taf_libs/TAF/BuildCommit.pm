package TAF::BuildCommit;
###############################################################################
# TAF::BuildCommit
#
# Created: November 2026
# Last Modified: November 2026
# Version: 1.1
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
# You should have received a copy of the GNU General Public License
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin St, Fifth Floor, Boston, MA 02110-1335
#
# Licensed under the GNU General Public License, version 2 or later (GPLv2+).
# See https://www.gnu.org/licenses/ for details.
#
# PURPOSE:
#     Provide a single, deterministic, contributor-proof entry point for
#     building a database source revision into an installable software package.
#
#     A source revision may be an explicit commit, release tag, other Git
#     revision, or the special value "latest". When "latest" is requested,
#     the configured external builder resolves the current remote HEAD of the
#     requested build branch to an immutable commit before building.
#
#     This module does not implement database-specific source build logic.
#     Instead, it validates framework configuration and delegates the actual
#     build to the configured external source-build script.
#
#     On successful completion, the generated install package becomes the
#     database software install package in the TAF context. The effective
#     source-build test-case tag is written to the configured last-built-tag
#     state file for consumption by subsequent production test cases.
#
# ARCHITECTURAL ROLE:
#     - Owns framework-level source-build validation.
#     - Accepts one source revision per BuildCommit() call.
#     - Validates all properties required by the configured builder.
#     - Validates the configured source-build script before execution.
#     - Creates and finalizes one builder log per resolved source revision.
#     - Passes the revision, build branch, and required paths to the builder.
#     - Reads machine-readable builder results from stdout.
#     - Validates the resolved commit and generated install package.
#     - Updates db_software_install_packages in $ctx.
#     - Resolves and preserves the effective source-build test-case tag.
#     - Writes the effective tag to the last-built-tag state file.
#     - Returns only OK or ERROR to the caller.
#
# WHAT THIS MODULE DOES NOT DO:
#     - Does not contain database-specific build commands.
#     - Does not implement CMake, configure, make, ninja, or other build logic.
#     - Does not iterate over source revision lists.
#     - Does not install the generated database software.
#     - Does not initialize, start, shut down, or configure a database.
#     - Does not execute benchmark test cases.
#     - Does not contain database-specific branch or version logic.
#     - Does not continue after an invalid or failed build.
#
# CONTRACT:
#     - Caller must pass the full TAF context hashref ($ctx).
#     - Caller must pass one source revision to BuildCommit().
#     - Required source-build properties must be defined and have substance.
#     - The configured source-build script must exist and be executable.
#     - The builder receives:
#           1. source commit, release tag, Git revision, or "latest"
#           2. build branch used when the requested revision is "latest"
#           3. build/install package directory
#           4. database source directory
#           5. revision-specific builder log path
#     - The builder must return exactly one of each marker on stdout:
#
#           TAF_BUILD_RESOLVED_COMMIT:<full-commit-id>
#           TAF_BUILD_INSTALL_PATH:<absolute-package-path>
#
#     - The resolved commit must be a full 40-character hexadecimal commit ID.
#     - The returned package must exist and have substance before acceptance.
#     - On successful build:
#           * db_software_install_packages is updated.
#           * test_case_tag is generated when not explicitly configured.
#           * the effective test-case tag is written to last_built_tag.
#           * the builder log is named using the resolved build identity.
#           * BuildCommit() returns OK.
#     - On any validation or build failure:
#           * BuildCommit() returns ERROR.
#           * an invalid package is never handed to the install subsystem.
#           * after successful preflight, stale last-built-tag state is removed
#             before the external builder is invoked.
#
# BUILD IDENTITY:
#     - For "latest" builds:
#
#           <build-branch>_<full-resolved-commit>
#
#     - For explicit commits, release tags, and other Git revisions:
#
#           <full-resolved-commit>
#
#     This identity is database-agnostic. Build branches are treated as opaque
#     values supplied to the configured database-specific builder.
#
# BUILDER LOG NAMES:
#     - For "latest" builds:
#
#           build-<build-branch>_<full-resolved-commit>.log
#
#     - For explicit commits, release tags, and other Git revisions:
#
#           build-<full-resolved-commit>.log
#
# GUARANTEES:
#     - Database-specific source-build implementation remains outside TAF core.
#     - Build failures are explicit and deterministic.
#     - One final builder log is used for each resolved source revision build.
#     - A successful return means the install package and last-built-tag state
#       are ready for the remaining TAF lifecycle.
#     - ActionWrappers does not need to understand build artifact locations or
#       database-specific build behavior.
#
# NOTES:
#     - Revision-list iteration belongs to ActionWrappers, not this module.
#     - Each BuildCommit() invocation represents exactly one source revision.
#     - Builder scripts remain database/build-system specific while this module
#       remains database agnostic.
###############################################################################

our $VERSION = '1.1';

#-------------------------------------------------------------------------------
# Imports
#-------------------------------------------------------------------------------

use Exporter 'import';
use File::Basename;
use File::Path qw(make_path);
use File::Spec;
use strict;
use warnings;

BEGIN {
    my $here   = File::Basename::dirname(__FILE__);
    my $parent = File::Spec->catdir($here, File::Spec->updir);

    unshift @INC, $parent unless grep { $_ eq $parent } @INC;
}

use TAF::Logging qw(
    PrintError
    PrintVerbose
);

use constant TAF_BUILD_COMMIT => 'TAF::BuildCommit -> ';

#===============================================================================
# Exports
#===============================================================================

our @EXPORT = qw(
    BuildCommit
);

#===============================================================================
#                                 Constants
#===============================================================================
use constant {
    TRUE   => 1,
    FALSE  => 0,
    OK     => 0,
    ERROR  => 1,
    KILLED => 2,
    ZERO   => 0,
    UNDEF  => undef,
};


#===============================================================================
# BuildCommit
#
# Purpose:
#     Build one database source revision into an installable software package.
#
# Parameters:
#     $ctx    : Framework context handle.
#     $commit : Source commit, release tag, Git revision, or "latest" to build.
#
# Behavior:
#     - Validates the source-build environment.
#     - Resolves the configured build branch, defaulting to main.
#     - Removes stale last-build state before invoking the builder.
#     - Creates an initial revision-specific builder log path.
#     - Invokes the configured external source builder.
#     - Reads TAF_BUILD_RESOLVED_COMMIT for the exact commit built.
#     - Reads TAF_BUILD_INSTALL_PATH for the generated install package.
#     - Validates the resolved commit and generated install package.
#     - Updates db_software_install_packages for the install subsystem.
#     - Generates a test-case tag when one was not supplied.
#     - Finalizes the builder log using the resolved build identity.
#     - Writes the effective test-case tag to the last-built-tag state file.
#     - Preserves an explicitly configured test_case_tag.
#
# Returns:
#     OK    : Build completed, install package was validated, final builder log
#             was established, and last-build state was written.
#     ERROR : Validation, builder execution, builder output, package validation,
#             log finalization, or state-file handling failed.
#===============================================================================

sub BuildCommit {
    my ($ctx, $commit) = @_;

    return ERROR if _preflightBuild($ctx, $commit) != OK;
    return ERROR if _PrepareLastBuiltTagFile($ctx) != OK;

    my $options_ref = $ctx->{options};

    my $build_script = $options_ref->{commit_build_script};
    my $builds_dir   = $options_ref->{build_packages_output_directory};
    my $source_dir   = $options_ref->{database_source_directory};
    my $build_branch = _ResolveBuildBranch($ctx);
    my $build_log    = _CreateInitialBuildLogPath($ctx, $commit);

    return ERROR if !defined $build_log;

    _PrintBuildConfiguration(
        $commit,
        $build_branch,
        $build_script,
        $source_dir,
        $builds_dir,
        $build_log
    );

    my ($builder_rc, $build_output) = _ExecuteBuilder(
        $build_script,
        $commit,
        $build_branch,
        $builds_dir,
        $source_dir,
        $build_log
    );

    return ERROR if $builder_rc != OK;

    my $resolved_commit = _ExtractBuilderMarker(
        $build_output,
        'TAF_BUILD_RESOLVED_COMMIT',
        $commit,
        $build_log
    );

    return ERROR if !defined $resolved_commit;

    $resolved_commit = lc($resolved_commit);

    if ($resolved_commit !~ /\A[0-9a-f]{40}\z/) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Builder returned an invalid resolved commit: $resolved_commit"
        );
        return ERROR;
    }

    my $install_package = _ExtractBuilderMarker(
        $build_output,
        'TAF_BUILD_INSTALL_PATH',
        $commit,
        $build_log
    );

    return ERROR if !defined $install_package;
    return ERROR if _ValidateInstallPackage($install_package) != OK;

    my $build_identity = _ResolveBuildIdentity(
        $commit,
        $build_branch,
        $resolved_commit
    );

    return ERROR if !defined $build_identity;

    my $effective_tag = _ResolveBuildTestCaseTag(
        $ctx,
        $build_identity
    );

    return ERROR if !defined $effective_tag;

    my $final_build_log = _FinalizeBuildLog(
        $ctx,
        $build_log,
        $build_identity
    );

    return ERROR if !defined $final_build_log;

    # Make the generated package available to the software installer.
    $options_ref->{db_software_install_packages} = $install_package;

    return ERROR
        if _WriteLastBuiltTag(
            $ctx,
            $effective_tag
        ) != OK;

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Source build completed for revision: $commit"
    );

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Resolved commit: $resolved_commit"
    );

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Build identity: $build_identity"
    );

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Effective test-case tag: $effective_tag"
    );

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Install package: $install_package"
    );

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Builder log: $final_build_log"
    );

    return OK;
}

#===============================================================================
# _ResolveBuildBranch
#
# Purpose:
#     Return the configured build branch or main when the configured value is
#     undefined, empty, null, or undef.
#===============================================================================

sub _ResolveBuildBranch {
    my ($ctx) = @_;

    my $build_branch =
        $ctx->{options}->{build_branch};

    if (
        !defined $build_branch ||
        $build_branch eq '' ||
        lc($build_branch) eq 'null' ||
        lc($build_branch) eq 'undef'
    ) {
        return 'main';
    }

    return $build_branch;
}

#===============================================================================
# _CreateInitialBuildLogPath
#
# Purpose:
#     Create the initial builder log path before the requested revision has
#     been resolved to an immutable commit.
#
# Behavior:
#     - Uses the request value only for the temporary build-time identity.
#     - The log is renamed after successful source resolution and build.
#===============================================================================

sub _CreateInitialBuildLogPath {
    my ($ctx, $commit) = @_;

    my $logs_dir =
        $ctx->{options}->{commit_build_logs_directory};

    my $request_name = $commit;
    $request_name =~ s/[^A-Za-z0-9._-]+/_/g;

    if ($request_name eq '') {
        PrintError(
            TAF_BUILD_COMMIT .
            "Unable to create a filesystem-safe builder log name for: $commit"
        );
        return undef;
    }

    return File::Spec->catfile(
        $logs_dir,
        "build-$request_name.log"
    );
}

#===============================================================================
# _ResolveBuildIdentity
#
# Purpose:
#     Return the immutable framework build identity.
#
# Behavior:
#     - For "latest", returns:
#
#           <build-branch>_<full-resolved-commit>
#
#     - For explicit commits, release tags, and other Git revisions, returns:
#
#           <full-resolved-commit>
#
#     - Treats the build branch as an opaque database-specific branch name.
#===============================================================================

sub _ResolveBuildIdentity {
    my (
        $commit,
        $build_branch,
        $resolved_commit
    ) = @_;

    if (
        !defined $resolved_commit ||
        $resolved_commit eq ''
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Resolved commit is not defined"
        );
        return undef;
    }

    my $build_identity;

    if (lc($commit) eq 'latest') {
        if (
            !defined $build_branch ||
            $build_branch eq ''
        ) {
            PrintError(
                TAF_BUILD_COMMIT .
                "Build branch is required when the requested revision is latest"
            );
            return undef;
        }

        $build_identity =
            $build_branch . '_' . $resolved_commit;
    }
    else {
        $build_identity = $resolved_commit;
    }

    $build_identity =~ s/[^A-Za-z0-9._-]+/_/g;

    if ($build_identity eq '') {
        PrintError(
            TAF_BUILD_COMMIT .
            "Unable to create a filesystem-safe build identity"
        );
        return undef;
    }

    return $build_identity;
}

#===============================================================================
# _PrepareLastBuiltTagFile
#
# Purpose:
#     Remove stale last-built-tag state before a new builder invocation.
#
# Behavior:
#     Removing stale state ensures that a failed build cannot leave an older
#     successful build tag for the production driver to consume.
#===============================================================================

sub _PrepareLastBuiltTagFile {
    my ($ctx) = @_;

    my $last_built_tag_file =
        $ctx->{files}->{last_built_tag};

    if (
        !defined $last_built_tag_file ||
        $last_built_tag_file eq ''
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Last built tag file is not defined"
        );
        return ERROR;
    }

    if (-e $last_built_tag_file) {
        unlink($last_built_tag_file) or do {
            PrintError(
                TAF_BUILD_COMMIT .
                "Unable to remove stale last built tag file: " .
                "$last_built_tag_file ($!)"
            );
            return ERROR;
        };

        PrintVerbose(
            TAF_BUILD_COMMIT .
            "Removed stale last built tag file: $last_built_tag_file"
        );
    }

    return OK;
}

#===============================================================================
# _PrintBuildConfiguration
#
# Purpose:
#     Print the framework-level configuration supplied to the source builder.
#===============================================================================

sub _PrintBuildConfiguration {
    my (
        $commit,
        $build_branch,
        $build_script,
        $source_dir,
        $builds_dir,
        $build_log
    ) = @_;

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Building revision: $commit"
    );

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Build branch: $build_branch"
    );

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Builder script: $build_script"
    );

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Database source directory: $source_dir"
    );

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Build installs directory: $builds_dir"
    );

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Initial builder log: $build_log"
    );

    return;
}

#===============================================================================
# _ExecuteBuilder
#
# Purpose:
#     Invoke the external source builder and capture its machine-readable
#     stdout.
#
# Builder Argument Contract:
#     1. requested commit, tag, Git revision, or latest
#     2. build branch used when the requested revision is latest
#     3. build/install directory
#     4. database source directory
#     5. revision-specific build log path
#
# Returns:
#     (OK,    $build_output) on success.
#     (ERROR, undef)         on failure.
#===============================================================================

sub _ExecuteBuilder {
    my (
        $build_script,
        $commit,
        $build_branch,
        $builds_dir,
        $source_dir,
        $build_log
    ) = @_;

    open(
        my $builder_fh,
        '-|',
        $build_script,
        $commit,
        $build_branch,
        $builds_dir,
        $source_dir,
        $build_log
    ) or do {
        PrintError(
            TAF_BUILD_COMMIT .
            "Unable to execute source builder: $build_script: $!"
        );
        return (ERROR, undef);
    };

    my $build_output = do {
        local $/;
        <$builder_fh>;
    };

    my $close_ok   = close($builder_fh);
    my $raw_status = $?;

    if (!$close_ok || $raw_status != 0) {
        my $exit_code =
            $raw_status == -1
                ? -1
                : $raw_status >> 8;

        PrintError(
            TAF_BUILD_COMMIT .
            "Source build failed for revision $commit, " .
            "exit code: $exit_code"
        );

        PrintVerbose(
            TAF_BUILD_COMMIT .
            "See builder log: $build_log"
        );

        return (ERROR, undef);
    }

    if (
        !defined $build_output ||
        $build_output eq ''
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Builder returned no machine-readable output " .
            "for revision: $commit"
        );

        PrintError(
            TAF_BUILD_COMMIT .
            "Builder log: $build_log"
        );

        return (ERROR, undef);
    }

    return (OK, $build_output);
}

#===============================================================================
# _ExtractBuilderMarker
#
# Purpose:
#     Extract exactly one machine-readable marker returned by the builder.
#
# Parameters:
#     $build_output : Captured builder stdout.
#     $marker_name  : Marker name without the trailing colon.
#     $commit       : Requested source revision.
#     $build_log    : Builder log path used in diagnostics.
#
# Returns:
#     Marker value on success.
#     undef on missing, duplicate, or empty marker value.
#===============================================================================

sub _ExtractBuilderMarker {
    my (
        $build_output,
        $marker_name,
        $commit,
        $build_log
    ) = @_;

    my @values =
        $build_output =~
        /^\Q$marker_name\E:\s*(.+?)\s*$/mg;

    if (!@values) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Builder did not return $marker_name " .
            "for revision: $commit"
        );

        PrintError(
            TAF_BUILD_COMMIT .
            "Builder log: $build_log"
        );

        return undef;
    }

    if (@values > 1) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Builder returned multiple $marker_name values " .
            "for revision: $commit"
        );

        PrintError(
            TAF_BUILD_COMMIT .
            "Builder log: $build_log"
        );

        return undef;
    }

    my $value = $values[0];

    if (
        !defined $value ||
        $value eq ''
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Builder returned an empty $marker_name " .
            "for revision: $commit"
        );

        return undef;
    }

    return $value;
}

#===============================================================================
# _ValidateInstallPackage
#
# Purpose:
#     Validate the source-build install package returned by the builder.
#===============================================================================

sub _ValidateInstallPackage {
    my ($install_package) = @_;

    if (!File::Spec->file_name_is_absolute($install_package)) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Builder returned a non-absolute install package path: " .
            $install_package
        );
        return ERROR;
    }

    if (!-f $install_package) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Install package does not exist: $install_package"
        );
        return ERROR;
    }

    if (!-s $install_package) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Install package is empty: $install_package"
        );
        return ERROR;
    }

    if (!-r $install_package) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Install package is not readable: $install_package"
        );
        return ERROR;
    }

    return OK;
}

#===============================================================================
# _ResolveBuildTestCaseTag
#
# Purpose:
#     Return the effective test-case tag for the completed source build.
#
# Behavior:
#     - Preserves an explicitly configured test_case_tag.
#     - Uses the resolved build identity when test_case_tag is not configured.
#     - Marks generated test-case tags with auto_generated_test_case_tag.
#     - When walking multiple commits, replaces a previously auto-generated
#       test_case_tag with the identity of the newly completed build.
#     - Updates test_case_tag in the framework options when generated.
#
#     This distinction is required because BuildCommit() may be called more
#     than once using the same framework context. Without tracking whether
#     the current tag was generated by TAF, the tag generated for the first
#     commit would appear to be configured when the second commit is built
#     and would incorrectly be reused.
#
# Returns:
#     Effective test-case tag.
#===============================================================================

sub _ResolveBuildTestCaseTag {
    my ($ctx, $build_identity) = @_;

    my $options_ref = $ctx->{options};
    my $flags_ref   = $ctx->{flags};

    my $test_case_tag = $options_ref->{test_case_tag};

    my $tag_is_unset =
        !defined $test_case_tag ||
        $test_case_tag eq '' ||
        lc($test_case_tag) eq 'null' ||
        lc($test_case_tag) eq 'undef';

    my $tag_is_auto_generated =
        $flags_ref->{auto_generated_test_case_tag};

    if ($tag_is_unset || $tag_is_auto_generated) {

        $test_case_tag = $build_identity;
        $options_ref->{test_case_tag} = $test_case_tag;
        $flags_ref->{auto_generated_test_case_tag} = TRUE;

        PrintVerbose(
            TAF_BUILD_COMMIT .
            "Auto-generated test case tag: $test_case_tag"
        );
    }
    else {

        PrintVerbose(
            TAF_BUILD_COMMIT .
            "Using configured test case tag: $test_case_tag"
        );
    }

    return $test_case_tag;
}

#===============================================================================
# _FinalizeBuildLog
#
# Purpose:
#     Rename the initial builder log using the immutable resolved build
#     identity.
#
# Behavior:
#     - For latest builds, the build identity contains branch and commit.
#     - For explicit revisions, the build identity contains only the resolved
#       commit.
#     - Replaces an existing log for the same resolved build identity.
#
# Returns:
#     Final builder log path on success.
#     undef on failure.
#===============================================================================

sub _FinalizeBuildLog {
    my (
        $ctx,
        $initial_build_log,
        $build_identity
    ) = @_;

    my $logs_dir =
        $ctx->{options}->{commit_build_logs_directory};

    my $final_build_log = File::Spec->catfile(
        $logs_dir,
        "build-$build_identity.log"
    );

    if ($initial_build_log eq $final_build_log) {
        return $final_build_log;
    }

    if (-e $final_build_log) {
        unlink($final_build_log) or do {
            PrintError(
                TAF_BUILD_COMMIT .
                "Unable to replace existing builder log: " .
                "$final_build_log ($!)"
            );
            return undef;
        };
    }

    rename(
        $initial_build_log,
        $final_build_log
    ) or do {
        PrintError(
            TAF_BUILD_COMMIT .
            "Unable to finalize builder log: " .
            "$initial_build_log -> $final_build_log ($!)"
        );
        return undef;
    };

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Final builder log: $final_build_log"
    );

    return $final_build_log;
}

#===============================================================================
# _WriteLastBuiltTag
#
# Purpose:
#     Write the effective source-build test-case tag for consumption by
#     subsequent production test cases.
#
# Behavior:
#     - Retrieves the state-file path from the TAF context.
#     - Creates the state file when it does not exist.
#     - Replaces the existing contents when the state file already exists.
#     - Writes exactly one tag followed by a newline.
#===============================================================================

sub _WriteLastBuiltTag {
    my ($ctx, $effective_tag) = @_;

    my $last_built_tag_file =
        $ctx->{files}->{last_built_tag};

    if (
        !defined $last_built_tag_file ||
        $last_built_tag_file eq ''
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Last built tag file is not defined"
        );
        return ERROR;
    }

    if (
        !defined $effective_tag ||
        $effective_tag eq ''
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Effective test-case tag is not defined"
        );
        return ERROR;
    }

    open(
        my $tag_fh,
        '>',
        $last_built_tag_file
    ) or do {
        PrintError(
            TAF_BUILD_COMMIT .
            "Unable to write last built tag file: " .
            "$last_built_tag_file ($!)"
        );
        return ERROR;
    };

    print {$tag_fh} $effective_tag . "\n";

    close($tag_fh) or do {
        PrintError(
            TAF_BUILD_COMMIT .
            "Unable to close last built tag file: " .
            "$last_built_tag_file ($!)"
        );
        return ERROR;
    };

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Last built tag written: $effective_tag"
    );

    PrintVerbose(
        TAF_BUILD_COMMIT .
        "Last built tag file: $last_built_tag_file"
    );

    return OK;
}

#===============================================================================
# _preflightBuild
#
# Purpose:
#     Validate all framework-level requirements before invoking the configured
#     external source builder.
#
# Parameters:
#     $ctx    : Framework context handle.
#     $commit : Source revision to build.
#
# Behavior:
#     - Validates the framework context.
#     - Validates the source revision.
#     - Requires the database source directory to exist and be readable.
#     - Creates the build installs directory when missing.
#     - Creates the builder logs directory when missing.
#     - Verifies generated-output directories are writable.
#     - Verifies the configured builder exists and is executable.
#     - Validates the configured last-built-tag state-file path.
#
# Returns:
#     OK    : Source-build environment is ready.
#     ERROR : One or more required values or paths are invalid.
#===============================================================================

sub _preflightBuild {
    my ($ctx, $commit) = @_;

    if (
        !defined $ctx ||
        ref($ctx) ne 'HASH'
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Framework context is not defined or is not a hash reference"
        );
        return ERROR;
    }

    if (
        !defined $ctx->{options} ||
        ref($ctx->{options}) ne 'HASH'
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Framework context options are not defined"
        );
        return ERROR;
    }

    if (
        !defined $ctx->{files} ||
        ref($ctx->{files}) ne 'HASH'
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Framework context files are not defined"
        );
        return ERROR;
    }

    my $options_ref = $ctx->{options};

    if (
        !defined $commit ||
        $commit !~ /\S/
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Source revision is not defined"
        );
        return ERROR;
    }

    my $last_built_tag_file =
        $ctx->{files}->{last_built_tag};

    if (
        !defined $last_built_tag_file ||
        $last_built_tag_file eq ''
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Last built tag file is not defined"
        );
        return ERROR;
    }

    my $last_built_tag_dir =
        File::Basename::dirname($last_built_tag_file);

    if (!-d $last_built_tag_dir) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Last built tag directory does not exist: " .
            $last_built_tag_dir
        );
        return ERROR;
    }

    if (!-w $last_built_tag_dir) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Last built tag directory is not writable: " .
            $last_built_tag_dir
        );
        return ERROR;
    }

    my $source_dir =
        $options_ref->{database_source_directory};

    if (
        !defined $source_dir ||
        $source_dir eq ''
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Database source directory is not defined"
        );
        return ERROR;
    }

    if (!File::Spec->file_name_is_absolute($source_dir)) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Database source directory is not an absolute path: $source_dir"
        );
        return ERROR;
    }

    if (!-d $source_dir) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Database source directory does not exist: $source_dir"
        );
        return ERROR;
    }

    if (!-r $source_dir) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Database source directory is not readable: $source_dir"
        );
        return ERROR;
    }

    my $builds_dir =
        $options_ref->{build_packages_output_directory};

    if (
        !defined $builds_dir ||
        $builds_dir eq ''
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Build installs directory is not defined"
        );
        return ERROR;
    }

    if (!File::Spec->file_name_is_absolute($builds_dir)) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Build installs directory is not an absolute path: $builds_dir"
        );
        return ERROR;
    }

    if (
        -e $builds_dir &&
        !-d $builds_dir
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Build installs path exists but is not a directory: $builds_dir"
        );
        return ERROR;
    }

    if (!-d $builds_dir) {
        eval {
            make_path($builds_dir);
        };

        if (
            $@ ||
            !-d $builds_dir
        ) {
            PrintError(
                TAF_BUILD_COMMIT .
                "Unable to create build installs directory: " .
                "$builds_dir: " . ($@ || $!)
            );
            return ERROR;
        }
    }

    if (!-w $builds_dir) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Build installs directory is not writable: $builds_dir"
        );
        return ERROR;
    }

    my $logs_dir =
        $options_ref->{commit_build_logs_directory};

    if (
        !defined $logs_dir ||
        $logs_dir eq ''
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Commit build logs directory is not defined"
        );
        return ERROR;
    }

    if (!File::Spec->file_name_is_absolute($logs_dir)) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Commit build logs directory is not an absolute path: $logs_dir"
        );
        return ERROR;
    }

    if (
        -e $logs_dir &&
        !-d $logs_dir
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Commit build logs path exists but is not a directory: $logs_dir"
        );
        return ERROR;
    }

    if (!-d $logs_dir) {
        eval {
            make_path($logs_dir);
        };

        if (
            $@ ||
            !-d $logs_dir
        ) {
            PrintError(
                TAF_BUILD_COMMIT .
                "Unable to create commit build logs directory: " .
                "$logs_dir: " . ($@ || $!)
            );
            return ERROR;
        }
    }

    if (!-w $logs_dir) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Commit build logs directory is not writable: $logs_dir"
        );
        return ERROR;
    }

    my $build_script =
        $options_ref->{commit_build_script};

    if (
        !defined $build_script ||
        $build_script eq ''
    ) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Commit build script is not defined"
        );
        return ERROR;
    }

    if (!File::Spec->file_name_is_absolute($build_script)) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Commit build script is not an absolute path: $build_script"
        );
        return ERROR;
    }

    if (!-f $build_script) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Commit build script does not exist: $build_script"
        );
        return ERROR;
    }

    if (!-r $build_script) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Commit build script is not readable: $build_script"
        );
        return ERROR;
    }

    if (!-x $build_script) {
        PrintError(
            TAF_BUILD_COMMIT .
            "Commit build script is not executable: $build_script"
        );
        return ERROR;
    }

    return OK;
}

###############################################################################
# Module terminator
###############################################################################

1;