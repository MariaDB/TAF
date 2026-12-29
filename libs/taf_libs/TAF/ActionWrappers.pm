package TAF::ActionWrappers;
#############################################################################
# TAF::ActionWrappers
#
# Created: December 2025
# Last Modified: December 2026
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
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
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
#     Provide deterministic, contributor-proof wrapper routines that unify
#     all high-level TAF actions (install, setup, run, archive, report,
#     start/stop database, and client setup). This module centralizes the
#     dispatch logic so that all framework actions follow a single,
#     consistent, explicitly documented call path.
#
# ARCHITECTURAL ROLE:
#     - Acts as the authoritative dispatch layer for all TAF actions.
#     - Delegates to subsystem modules without modifying their behavior:
#           * TAF::DatabaseSoftwareInstalls  - install and install validation
#           * TAF::Database                  - db_init, db_start, db_stop, plugin load
#           * TAF::Client                    - client setup
#           * TAF::Run                       - test execution
#           * TAF::Archive                   - result archiving
#           * TAF::Reports                   - report generation
#     - Ensures all exported actions follow uniform sequencing and error
#       propagation rules.
#     - Provides underscore-prefixed internal helpers to keep exported
#       wrappers concise and contributor-proof.
#
# WHAT THIS MODULE DOES NOT DO:
#     - Does not implement installation logic (delegated to
#       DatabaseSoftwareInstalls).
#     - Does not implement database lifecycle logic (delegated to Database).
#     - Does not implement client build logic (delegated to Client).
#     - Does not interpret test results or generate reports.
#     - Does not modify context structures except where explicitly required
#       (e.g., skip_database_shutdown flag).
#     - Does not log errors beyond pass-through; subsystems own diagnostics.
#
# CONTRACT:
#     - Caller must provide a fully populated $ctx containing:
#           ctx->{options}
#           ctx->{dirs}
#           ctx->{files}
#           ctx->{flags}
#           ctx->{obj}
#           ctx->{taf_var}
#     - All delegated subsystem calls must return OK or ERROR.
#     - This module must not alter subsystem return codes.
#     - All failures must be explicit; no silent fallbacks are permitted.
#
# GUARANTEES:
#     - All action flows are deterministic and follow documented sequencing.
#     - All wrappers propagate subsystem return codes verbatim.
#     - No wrapper performs hidden preprocessing or mutation.
#     - Internal helpers (_prefixed) provide a stable dispatch surface.
#
# NOTES:
#     - This module defines the canonical action entry points used by the
#       command-line dispatcher and by test-suite automation.
#     - Any change to action sequencing must be reflected in this header and
#       documented in the TAF manual.
#     - This module intentionally contains no business logic; it is a pure
#       orchestration layer.
#############################################################################
our $VERSION = '5.1';
#-------------------------------------------------------------------------------
#                            Imports
#-------------------------------------------------------------------------------
use Exporter 'import';
use File::Spec;
use File::Basename;
use strict;
use warnings;

BEGIN {
    use File::Basename;
    use File::Spec;
    my $here   = File::Basename::dirname(__FILE__);
    my $parent = File::Spec->catdir($here, File::Spec->updir);
    unshift @INC, $parent unless grep { $_ eq $parent } @INC;
}

use TAF::Logging qw(PrintError
                    PrintVerbose
                    PrintWarning
                    PrintHeader
                    StageStart
                    StageEnd
                    TAFMsg);

use TAF::Utilities;
#===============================================================================
#                       Exported ActionWrappers
#===============================================================================
our @EXPORT = qw(
    ArchiveResults
    GenerateReports
    RunTestCases

    BuildClientExit
    BuildClientRun
   
    BuildBothServerClientInstallInitDBRunTests
    BuildInstallInitStartDbRunTests

    InstallInitDbExit
    InstallInitStartDbExit
    InstallInitStartDbRunTests
    InstallInitStartDbBuildClientRunTests
   
    WalkInstallsInitStartDbRunTests
    WalkInstallsInitStartDbBuildClientRunTests

    InitDbExit
    InitStartDbExit
    InitStartDbRunTests
    InitStartDbBuildClientRunTests
    
    ShutdownDb
    ShutdownDbHard

    StartDbExit
    StartDbRunTests
    StartDbBuildClientRunTests
);

#===============================================================================
#                            Constants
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
#                             Notes
#===============================================================================
#
# Error handling is pass-through: if a called module returns ERROR, that
# component is responsible for logging or reporting the failure. 
#
# This wrapper does not add to message log/screen.
#
#===============================================================================
#                   ActionWrappers Functions
#===============================================================================
#
# Subroutines implementing Action Wrappers logic for TAF.
# Each routine follows contributor proof headers with
# explicit Purpose, Behavior, Parameters, and Returns.
#===============================================================================

#===============================================================================
#                         Generic Actions
#===============================================================================

#===============================================================================
# ArchiveResults
#
# Purpose:
#     Exported wrapper to archive test results from the current or previous run.
#     Ensures leftover artifacts (from failures or incomplete shutdowns) are
#     captured and stored in the archive repository.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Delegates directly to TAF::Archive::ArchiveResults($ctx, UNDEF).
#     - Performs no preprocessing or validation.
#
# Returns:
#     OK    : results archived successfully.
#     ERROR : archiving failed.
#
# Notes:
#     This wrapper is intentionally minimal and performs no install or plugin
#     validation. It is safe to call even when the framework is in a partial
#     or failed state.
#===============================================================================
sub ArchiveResults{
    my ($ctx) = @_; 
    return TAF::Archive::ArchiveResults($ctx, UNDEF);
}

#===============================================================================
# GenerateReports
#
# Purpose:
#     Exported wrapper to execute the reporting stage of the framework.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Delegates directly to TAF::Reports::GenerateReport($ctx).
#     - Reporting subsystem determines which reports to generate.
#
# Returns:
#     OK    : reporting succeeded or was intentionally skipped.
#     ERROR : reporting failed.
#
# Notes:
#     No install or plugin validation is required for reporting.
#===============================================================================
sub GenerateReports{
    my ($ctx) = @_; 
    return TAF::Reports::GenerateReport($ctx);
}

#===============================================================================
# RunTestCases
#
# Purpose:
#     Exported wrapper to execute test cases against an already running
#     database server.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Calls internal _Run() helper.
#     - Executes all configured test cases.
#
# Returns:
#     OK    : all tests executed successfully.
#     ERROR : one or more tests failed.
#
# Notes:
#     This wrapper does not start or initialize the database. The caller must
#     ensure the database is already running.
#===============================================================================
sub RunTestCases{
     my ($ctx) = @_;
     return _Run($ctx);
}

#===============================================================================
#                          Client Buid Actions
#===============================================================================

#===============================================================================
# BuildClientExit
#
# Purpose:
#     Exported wrapper to perform client build and setup operations.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Delegates to internal _ClientSetup().
#
# Returns:
#     OK    : client setup completed successfully.
#     ERROR : client setup failed.
#
# Notes:
#     Client setup requires install resolution but does not require plugin load.
#===============================================================================

sub BuildClientExit{
    my ($ctx) = @_;
    return _ClientSetup($ctx);
}

#===============================================================================
# BuildClientRun
#
# Purpose:
#     Exported wrapper to build the client and immediately run test cases.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Calls _ClientSetup().
#     - Calls _Run().
#
# Returns:
#     OK    : client built and tests executed successfully.
#     ERROR : client build or test execution failed.
#===============================================================================
sub BuildClientRun {
    my ($ctx) = @_;
    return ERROR if _ClientSetup($ctx) != OK;
    return _Run($ctx);
}

#===============================================================================
#                     Database Source Buid Actions
#===============================================================================
#===============================================================================
# BuildInstallInitStartDbRunTests
#
# Purpose:
#     Build, install, initialize, start, and test each configured database
#     source commit.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Parses the configured commit list.
#     - Builds one commit at a time.
#     - Installs the generated software package.
#     - Invalidates state associated with the previous active installation.
#     - Initializes and starts the newly installed database.
#     - Runs the configured tests.
#     - Repeats the lifecycle for each commit.
#
# Returns:
#     OK    : every configured commit completed the lifecycle successfully.
#     ERROR : validation, build, install, initialization, startup, or testing
#             failed.
#===============================================================================
sub BuildInstallInitStartDbRunTests {
    my ($ctx) = @_;

    my $commits = $ctx->{options}->{commits};

    if (!defined $commits || $commits eq '' || lc($commits) eq 'undef') {
        PrintError(
            "ActionWrappers::BuildInstallInitStartDbRunTests -> " .
            "No source commits were provided"
        );
        return ERROR;
    }

    my @commitsToBuild = ref($commits) eq 'ARRAY'
        ? @{$commits}
        : split(/\s*,\s*/, $commits);

    @commitsToBuild = grep {
        defined $_ && $_ =~ /\S/ && lc($_) ne 'undef'
    } @commitsToBuild;

    if (!@commitsToBuild) {
        PrintError(
            "ActionWrappers::BuildInstallInitStartDbRunTests -> " .
            "No valid source commits were provided"
        );
        return ERROR;
    }

    foreach my $commit (@commitsToBuild) {

        # Each commit begins a new test lifecycle.
        $ctx->{state}->{initial_test_setup_done} = FALSE;
        $ctx->{state}->{restore_created}         = FALSE;

        # A new database software installation is now active.
        # Invalidate state resolved or loaded for the previous installation.
        $ctx->{taf_var}->{db_software_install_resolved} = FALSE;
        $ctx->{obj}->{db_plugin} = UNDEF;

        # Run the cycle
        return ERROR if _BuildCommit($ctx, $commit) != OK;
        return ERROR if _installDbSfw($ctx) != OK;
        return ERROR if _DbInit($ctx)  != OK;
        return ERROR if _DbStart($ctx) != OK;
        return ERROR if _Run($ctx)     != OK;
        return ERROR if _DbStop($ctx)  != OK;
    }

    return OK;
}

#===============================================================================
# BuildBothServerClientInstallInitDBRunTests
#
# Purpose:
#     Build each configured database source commit, install and initialize the
#     resulting database software, build/setup the test client, and run
#     the configured tests against each database build.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Parses and validates the configured commit list.
#     - Processes one database source commit at a time.
#     - Resets per-test lifecycle state for each commit.
#     - Invalidates database plugin and software-install state associated with
#       the previously active database installation.
#     - Builds the database software for the current source commit.
#     - Installs the generated database software package.
#     - Initializes and starts the newly installed database.
#     - Builds/setups the test client
#     - Runs the configured tests against the active database installation.
#     - Stops the database after testing completes.
#     - Repeats the database build/install/test lifecycle for each commit.
#
# Returns:
#     OK    : every configured commit completed the lifecycle successfully.
#     ERROR : commit validation, database build/install, initialization,
#             startup, client setup, testing, or database shutdown failed.
#===============================================================================
sub BuildBothServerClientInstallInitDBRunTests {
    my ($ctx) = @_;

    my $commits = $ctx->{options}->{commits};

    if (!defined $commits || $commits eq '' || lc($commits) eq 'undef') {
        PrintError(
            "ActionWrappers::BuildBothServerClientInstallInitDBRunTests -> " .
            "No source commits were provided"
        );
        return ERROR;
    }

    my @commitsToBuild = ref($commits) eq 'ARRAY'
        ? @{$commits}
        : split(/\s*,\s*/, $commits);

    @commitsToBuild = grep {
        defined $_ && $_ =~ /\S/ && lc($_) ne 'undef'
    } @commitsToBuild;

    if (!@commitsToBuild) {
        PrintError(
            "ActionWrappers::BuildBothServerClientInstallInitDBRunTests -> " .
            "No valid source commits were provided"
        );
        return ERROR;
    }

    foreach my $commit (@commitsToBuild) {

        # Each commit begins a new test lifecycle.
        $ctx->{state}->{initial_test_setup_done} = FALSE;
        $ctx->{state}->{restore_created}         = FALSE;

        # A new database software installation is now active.
        # Invalidate state resolved or loaded for the previous installation.
        $ctx->{taf_var}->{db_software_install_resolved} = FALSE;
        $ctx->{obj}->{db_plugin} = UNDEF;

        # Run the database build/install/test cycle.
        return ERROR if _BuildCommit($ctx, $commit) != OK;
        return ERROR if _installDbSfw($ctx)          != OK;
        return ERROR if _DbInit($ctx)                != OK;
        return ERROR if _DbStart($ctx)               != OK;

        # The test client only needs to be built/setup once.
        return ERROR if _ClientSetup($ctx) != OK;
        
        # Run test cases
        return ERROR if _Run($ctx)    != OK;
        
        # Bring db down
        return ERROR if _DbStop($ctx) != OK;
    }

    return OK;
}

#===============================================================================
# WalkInstallsInitStartDbRunTests
#
# Purpose:
#     Walk a configured list of existing database software installations,
#     activating, initializing, starting, testing, and shutting down each
#     installation in sequence.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Reads the comma-delimited installs_to_walk option.
#     - Validates that at least one install was provided.
#     - For each configured install:
#           * Reset test setup lifecycle state.
#           * Invalidate install and database plugin state from the previous
#             installation.
#           * Activate the requested database software installation.
#           * Initialize the database.
#           * Start the database.
#           * Run the configured test cases.
#           * Shut down the database before advancing to the next install.
#
# Returns:
#     OK
#         Every configured installation completed the lifecycle successfully.
#
#     ERROR
#         Validation, install activation, database initialization, startup,
#         test execution, or shutdown failed.
#
# Notes:
#     - Existing database software installations are reused; no source build
#       or database software installation is performed by this action.
#     - Relative install names are resolved by DatabaseSoftwareInstalls.
#     - Each installation begins a new test lifecycle.
#===============================================================================
sub WalkInstallsInitStartDbRunTests {
    my ($ctx) = @_;

    my $installs = $ctx->{options}->{installs_to_walk};

    if (!defined $installs || $installs eq '' || lc($installs) eq 'undef') {
        PrintError(
            "ActionWrappers::WalkInstallsInitStartDbRunTests -> " .
            "No database software installs were provided"
        );
        return ERROR;
    }

    my @installsToWalk = ref($installs) eq 'ARRAY'
        ? @{$installs}
        : split(/\s*,\s*/, $installs);

    @installsToWalk = grep {
        defined $_ && $_ =~ /\S/ && lc($_) ne 'undef'
    } @installsToWalk;

    if (!@installsToWalk) {
        PrintError(
            "ActionWrappers::WalkInstallsInitStartDbRunTests -> " .
            "No valid database software installs were provided"
        );
        return ERROR;
    }

    foreach my $install (@installsToWalk) {

        # Each install begins a new test lifecycle.
        $ctx->{state}->{initial_test_setup_done} = FALSE;
        $ctx->{state}->{restore_created}         = FALSE;

        # A different database software installation is becoming active.
        # Invalidate state resolved or loaded for the previous installation.
        $ctx->{taf_var}->{db_software_install_resolved} = FALSE;
        $ctx->{obj}->{db_plugin} = UNDEF;

        # Run the cycle.
        return ERROR
            if TAF::DatabaseSoftwareInstalls::SetActiveInstall($ctx, $install) != OK;

        return ERROR if _DbInit($ctx)  != OK;
        return ERROR if _DbStart($ctx) != OK;
        return ERROR if _Run($ctx)     != OK;
        return ERROR if _DbStop($ctx)  != OK;
    }

    return OK;
}

#===============================================================================
# WalkInstallsInitStartDbBuildClientRunTests
#
# Purpose:
#     Walk a configured list of existing database software installations,
#     activating, initializing, starting, building/setting up the test client,
#     testing, and shutting down each installation in sequence.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Reads the comma-delimited installs_to_walk option.
#     - Validates that at least one install was provided.
#     - For each configured install:
#           * Reset test setup lifecycle state.
#           * Invalidate install and database plugin state from the previous
#             installation.
#           * Activate the requested database software installation.
#           * Initialize the database.
#           * Start the database.
#           * Build/setup the test client for the active database installation.
#           * Run the configured test cases.
#           * Shut down the database before advancing to the next install.
#
# Returns:
#     OK
#         Every configured installation completed the lifecycle successfully.
#
#     ERROR
#         Validation, install activation, database initialization, startup,
#         client setup, test execution, or shutdown failed.
#
# Notes:
#     - Existing database software installations are reused; no source build
#       or database software installation is performed by this action.
#     - The test client is rebuilt/setup for each active database installation.
#     - Relative install names are resolved by DatabaseSoftwareInstalls.
#     - Each installation begins a new test lifecycle.
#===============================================================================
sub WalkInstallsInitStartDbBuildClientRunTests {
    my ($ctx) = @_;

    my $installs = $ctx->{options}->{installs_to_walk};

    if (!defined $installs || $installs eq '' || lc($installs) eq 'undef') {
        PrintError(
            "ActionWrappers::WalkInstallsInitStartDbBuildClientRunTests -> " .
            "No database software installs were provided"
        );
        return ERROR;
    }

    my @installsToWalk = ref($installs) eq 'ARRAY'
        ? @{$installs}
        : split(/\s*,\s*/, $installs);

    @installsToWalk = grep {
        defined $_ && $_ =~ /\S/ && lc($_) ne 'undef'
    } @installsToWalk;

    if (!@installsToWalk) {
        PrintError(
            "ActionWrappers::WalkInstallsInitStartDbBuildClientRunTests -> " .
            "No valid database software installs were provided"
        );
        return ERROR;
    }

    foreach my $install (@installsToWalk) {

        # Each install begins a new test lifecycle.
        $ctx->{state}->{initial_test_setup_done} = FALSE;
        $ctx->{state}->{restore_created}         = FALSE;

        # A different database software installation is becoming active.
        # Invalidate state resolved or loaded for the previous installation.
        $ctx->{taf_var}->{db_software_install_resolved} = FALSE;
        $ctx->{obj}->{db_plugin} = UNDEF;

        # Activate the requested existing database software installation.
        return ERROR
            if TAF::DatabaseSoftwareInstalls::SetActiveInstall($ctx, $install) != OK;

        # Initialize and start the active database installation.
        return ERROR if _DbInit($ctx)  != OK;
        return ERROR if _DbStart($ctx) != OK;

        # Build/setup the test client for this active database installation.
        return ERROR if _ClientSetup($ctx) != OK;

        # Run the configured test cases.
        return ERROR if _Run($ctx) != OK;

        # Bring the database down before advancing to the next installation.
        return ERROR if _DbStop($ctx) != OK;
    }

    return OK;
}


#===============================================================================
#                          Install Actions
#===============================================================================

#===============================================================================
# InstallInitDbExit
#
# Purpose:
#     Install database software and initialize the database, then exit.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Calls _installDbSfw().
#     - Calls _DbInit().
#
# Returns:
#     OK    : install and init succeeded.
#     ERROR : install or init failed.
#===============================================================================
sub InstallInitDbExit {
    my ($ctx) = @_;
    return ERROR if _installDbSfw($ctx) != OK;
    return _DbInit($ctx);
}

#===============================================================================
# InstallInitStartDbExit
#
# Purpose:
#     Install database software, initialize the database, start it, then exit.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Sets skip_database_shutdown flag.
#     - Calls _installDbSfw().
#     - Calls _DbInit().
#     - Calls _DbStart().
#
# Returns:
#     OK    : install, init, and start succeeded.
#     ERROR : any step failed.
#===============================================================================
sub InstallInitStartDbExit {
    my ($ctx) = @_;
    $ctx->{options}->{skip_database_shutdown} = TRUE;
    return ERROR if _installDbSfw($ctx) != OK;
    return ERROR if _DbInit($ctx) != OK;
    return _DbStart($ctx);
}

#===============================================================================
# InstallInitStartDbRunTests
#
# Purpose:
#     Install database software, initialize and start the database, then run tests.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Calls _installDbSfw().
#     - Calls _DbInit().
#     - Calls _DbStart().
#     - Calls _Run().
#
# Returns:
#     OK    : all steps succeeded.
#     ERROR : any step failed.
#===============================================================================

sub InstallInitStartDbRunTests {
    my ($ctx) = @_;
    return ERROR if _installDbSfw($ctx) != OK;
    return ERROR if _DbInit($ctx) != OK;
    return ERROR if _DbStart($ctx) != OK;
    return _Run($ctx);
}

#===============================================================================
# InstallInitStartDbBuildClientRunTests
#
# Purpose:
#     Full install + init + start + client build + test execution flow.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Calls _installDbSfw().
#     - Calls _DbInit().
#     - Calls _DbStart().
#     - Calls _ClientSetup().
#     - Calls _Run().
#
# Returns:
#     OK    : full flow succeeded.
#     ERROR : any step failed.
#===============================================================================
sub InstallInitStartDbBuildClientRunTests {
    my ($ctx) = @_;
    return ERROR if _installDbSfw($ctx) != OK;
    return ERROR if _DbInit($ctx) != OK;
    return ERROR if _DbStart($ctx) != OK;
    return ERROR if _ClientSetup($ctx) != OK;
    return _Run($ctx);
}

#===============================================================================
# InitDbExit
#
# Purpose:
#     Initialize the database using the active installation, then exit.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Calls _DbInit().
#
# Returns:
#     OK    : init succeeded.
#     ERROR : init failed.
#===============================================================================
sub InitDbExit {
    my ($ctx) = @_;
    return _DbInit($ctx);
}

#===============================================================================
# InitStartDbExit
#
# Purpose:
#     Initialize and start the database, then exit.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Sets skip_database_shutdown flag.
#     - Calls _DbInit().
#     - Calls _DbStart().
#
# Returns:
#     OK    : init and start succeeded.
#     ERROR : any step failed.
#===============================================================================
sub InitStartDbExit {
    my ($ctx) = @_;
    $ctx->{options}->{skip_database_shutdown} = TRUE;
    return ERROR if _DbInit($ctx) != OK;
    return _DbStart($ctx);
}

#===============================================================================
# InitStartDbRunTests
#
# Purpose:
#     Initialize and start the database, then run tests.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Calls _DbInit().
#     - Calls _DbStart().
#     - Calls _Run().
#
# Returns:
#     OK    : all steps succeeded.
#     ERROR : any step failed.
#===============================================================================
sub InitStartDbRunTests {
    my ($ctx) = @_;
    return ERROR if _DbInit($ctx) != OK;
    return ERROR if _DbStart($ctx) != OK;
    return _Run($ctx);
}

#===============================================================================
# InitStartDbBuildClientRunTests
#
# Purpose:
#     Initialize and start the database, build the client, then run tests.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Calls _DbInit().
#     - Calls _DbStart().
#     - Calls _ClientSetup().
#     - Calls _Run().
#
# Returns:
#     OK    : full flow succeeded.
#     ERROR : any step failed.
#===============================================================================
sub InitStartDbBuildClientRunTests {
    my ($ctx) = @_;
    return ERROR if _DbInit($ctx) != OK;
    return ERROR if _DbStart($ctx) != OK;
    return ERROR if _ClientSetup($ctx) != OK;
    return _Run($ctx);
}

#===============================================================================
#                            Start Actions
#===============================================================================

#===============================================================================
# StartDbExit
#
# Purpose:
#     Start the database server using the active installation, then exit.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Sets skip_database_shutdown flag.
#     - Calls _DbStart().
#
# Returns:
#     OK    : start succeeded.
#     ERROR : start failed.
#===============================================================================
sub StartDbExit {
    my ($ctx) = @_;
    $ctx->{options}->{skip_database_shutdown} = TRUE;
    return _DbStart($ctx);
}

#===============================================================================
# StartDbRunTests
#
# Purpose:
#     Start the database server, then run tests.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Calls _DbStart().
#     - Calls _Run().
#
# Returns:
#     OK    : start and test execution succeeded.
#     ERROR : any step failed.
#===============================================================================
sub StartDbRunTests {
    my ($ctx) = @_;
    return ERROR if _DbStart($ctx) != OK;
    return _Run($ctx);
}

#===============================================================================
# StartDbBuildClientRunTests
#
# Purpose:
#     Start the database server, build the client, then run tests.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Calls _DbStart().
#     - Calls _ClientSetup().
#     - Calls _Run().
#
# Returns:
#     OK    : full flow succeeded.
#     ERROR : any step failed.
#===============================================================================
sub StartDbBuildClientRunTests {
    my ($ctx) = @_;
    return ERROR if _DbStart($ctx) != OK;
    return ERROR if _ClientSetup($ctx) != OK;
    return _Run($ctx);
}

#===============================================================================
#                         Shutdown Actions
#===============================================================================

#===============================================================================
# ShutdownDb
#
# Purpose:
#     Cleanly stop the active database server.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Calls _DbStop().
#
# Returns:
#     OK    : shutdown succeeded.
#     ERROR : shutdown failed.
#
# Notes:
#     Requires install + plugin validation to ensure the correct plugin
#     shutdown routine is invoked.
#===============================================================================
sub ShutdownDb{
     my ($ctx) = @_;
     return _DbStop($ctx);
}

#===============================================================================
# ShutdownDbHard
#
# Purpose:
#     Force-stop the database server without requiring install or plugin state.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Delegates directly to TAF::Database::DbStopHard($ctx).
#
# Returns:
#     OK, ERROR, or KILLED depending on subsystem behavior.
#
# Notes:
#     This is the only shutdown path that bypasses install and plugin checks.
#===============================================================================
sub ShutdownDbHard {
    my ($ctx) = @_;
    return TAF::Database::DbStopHard($ctx);
}

#===============================================================================
#                          Internal Subs
#===============================================================================

#===============================================================================
# _BuildCommit
#
# Purpose:
#     Build one database source commit into an installable package.
#
# Parameters:
#     $ctx    : Framework context handle.
#     $commit : Source commit to build.
#
# Behavior:
#     - Delegates the build to TAF::BuildCommit::BuildCommit().
#     - BuildCommit updates db_software_install_packages on success.
#
# Returns:
#     OK    : commit build succeeded.
#     ERROR : commit build failed.
#===============================================================================
sub _BuildCommit {
    my ($ctx, $commit) = @_;

    my $st = StageStart("ActionWrappers::_BuildCommit -> ");

    my $rc = TAF::BuildCommit::BuildCommit($ctx, $commit);

    StageEnd($st);

    return $rc;
}

#===============================================================================
# _EnsureInstallAndPlugin
#
# Purpose:
#     Internal helper to guarantee install resolution, database configuration,
#     and database plugin readiness before a database action continues.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Calls _EnsureInstallResolved().
#     - Calls _EnsureDbConfig() to resolve and generate the active database
#       configuration.
#     - Calls _EnsurePluginLoaded().
#
# Returns:
#     OK    : install, database configuration, and plugin checks succeeded.
#     ERROR : any required step failed.
#===============================================================================
sub _EnsureInstallAndPlugin {
    my ($ctx) = @_;

    return ERROR if _EnsureInstallResolved($ctx) != OK;
    return ERROR if _EnsureDbConfig($ctx) != OK;
    return ERROR if _EnsurePluginLoaded($ctx) != OK;

    return OK;
}

#===============================================================================
# _EnsureDbConfig
#
# Purpose:
#     Resolve and generate the active database configuration before the
#     database plugin is loaded or database initialization begins.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Delegates configuration resolution and generation to
#       TAF::DatabaseConfigurationHandler::LoadAndBuildDBCFG().
#     - Always rebuilds the database configuration using the configured
#       source precedence.
#     - Ensures db_config_file points to the newly generated configuration.
#
# Returns:
#     OK    : database configuration was resolved and generated successfully.
#     ERROR : database configuration resolution or generation failed.
#===============================================================================
sub _EnsureDbConfig {
    my ($ctx) = @_;

    my $rc = TAF::DatabaseConfigurationHandler::LoadAndBuildDBCFG($ctx);

    if ($rc != OK) {
        PrintError("Failed to resolve database configuration");
        return ERROR;
    }

    return OK;
}

#===============================================================================
# _EnsureInstallResolved
#
# Purpose:
#     Internal sanity check to confirm that the database software installation
#     has already been resolved and validated by the DB configuration handler.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Checks ctx->{taf_var}{db_software_install_resolved}.
#     - If TRUE, install was resolved earlier and the action may proceed.
#     - If FALSE, this indicates a framework misuse (DB actions invoked before
#       DB config resolution). An error is returned.
#
# Returns:
#     OK    : install was previously resolved.
#     ERROR : install not resolved; DB actions cannot continue.
#===============================================================================
sub _EnsureInstallResolved {
    my ($ctx) = @_;

    # If DB software install was not resolved earlier by DB config handler,
    # this is a framework bug / misuse of actions.
    if (!$ctx->{taf_var}{db_software_install_resolved}) {
        my $res = TAF::DatabaseSoftwareInstalls::ResolveAndValidateInstall($ctx);
        if ($res != OK) {
            PrintError("Database software install not resolved before DB action");
            return ERROR;
        }
    }

    # Already resolved, nothing to do.
    return OK;
}

#===============================================================================
# _EnsurePluginLoaded
#
# Purpose:
#     Internal helper to guarantee that the database plugin is loaded and valid.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Checks ctx->{obj}{db_plugin}.
#     - If undef, calls _ValidateInstallLoadDbPlugin().
#
# Returns:
#     OK    : plugin loaded.
#     ERROR : plugin validation or load failed.
#===============================================================================
sub _EnsurePluginLoaded {
    my ($ctx) = @_;

    # Plugin already loaded? Nothing to do.
    return OK if defined $ctx->{obj}{db_plugin};

    # Load + validate plugin.
    my $rc = _ValidateInstallLoadDbPlugin($ctx);
    return ERROR if $rc != OK;

    return OK;
}

#===============================================================================
# _ValidateInstallLoadDbPlugin
#
# Purpose:
#     Validate the resolved installation and load the appropriate database plugin.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Delegates to TAF::Database::ValidateInstallLoadDbPlugin().
#
# Returns:
#     OK    : plugin loaded and valid.
#     ERROR : validation or load failed.
#===============================================================================
sub _ValidateInstallLoadDbPlugin{
    my ($ctx) = @_;
    return 
        TAF::Database::ValidateInstallLoadDbPlugin($ctx);
}

#===============================================================================
# _ClientSetup
#
# Purpose:
#     Internal helper to perform client build and setup operations.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Ensures install is resolved.
#     - Delegates to TAF::Client::ClientSetup().
#
# Returns:
#     OK    : client setup succeeded.
#     ERROR : client setup failed.
#===============================================================================
sub _ClientSetup{
     my ($ctx) = @_;
    return ERROR if _EnsureInstallResolved($ctx) != OK;
    return TAF::Client::ClientSetup($ctx->{dirs}->{test_suite_source_code},
                                    $ctx->{options}->{db_software_install_dir},
                                    $ctx->{options}->{cmake_path},
                                    $ctx->{options}->{skip_client_builds},
                                    $ctx->{options}->{logs_dir},
                                    $ctx->{obj});
}

#===============================================================================
# _DbInit
#
# Purpose:
#     Internal helper to initialize the database using the active installation
#     and loaded plugin.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Ensures install + plugin readiness.
#     - Cleans tmp_dir.
#     - Delegates to TAF::Database::DbInit().
#
# Returns:
#     OK    : init succeeded.
#     ERROR : init failed.
#===============================================================================
sub _DbInit {
    my ($ctx) = @_;

    my $st = StageStart("ActionWrappers::_DbInit -> ");
    
    return ERROR if _EnsureInstallAndPlugin($ctx) != OK;

    # Framework-level tmp_dir and runtime cleanup (before any plugin touches it)
    TAF::Utilities::CleanRuntimeDir($ctx);

    # Delegate to the database subsystem
    my $rc = TAF::Database::DbInit($ctx);

    StageEnd($st);
    return $rc;
}

#===============================================================================
# _DbStart
#
# Purpose:
#     Internal helper to start the database server.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Ensures install + plugin readiness.
#     - Delegates to TAF::Database::DbStart().
#
# Returns:
#     OK    : start succeeded.
#     ERROR : start failed.
#===============================================================================
sub _DbStart{
    my ($ctx) = @_;
    return ERROR if _EnsureInstallAndPlugin($ctx) != OK;
    return TAF::Database::DbStart($ctx);
}

#===============================================================================
# _DbStop
#
# Purpose:
#     Internal helper to cleanly stop the active database server.
#
# Parameters:
#     $ctx : Framework context handle.
#
# Behavior:
#     - Ensures install + plugin readiness.
#     - Delegates to TAF::Database::DbStop().
#
# Returns:
#     OK    : stop succeeded.
#     ERROR : stop failed.
#===============================================================================
sub _DbStop{
    my ($ctx) = @_;
    return ERROR if _EnsureInstallAndPlugin($ctx) != OK;
    return TAF::Database::DbStop($ctx);
}

#===============================================================================
# _installDbSfw
#
# Purpose:
#     Internal helper to perform a database software installation using the
#     framework's install subsystem. This routine performs no validation or
#     preprocessing; it simply delegates to the installer.
#
# Parameters:
#     $ctx : Framework context handle containing options, dirs, files, flags,
#            obj (framework object registry), and taf_var.
#
# Behavior:
#     - Delegates to TAF::DatabaseSoftwareInstalls::DoInstall($ctx).
#     - DoInstall() performs package validation, extraction, normalization,
#       finalization, and updates ctx->{files}->{active_install}.
#     - Returns the subsystem result without modification.
#
# Returns:
#     OK    : installation succeeded.
#     ERROR : installation failed.
#
# Notes:
#     - This helper does not resolve or validate the install; callers must rely
#       on _EnsureInstallResolved() after installation if further actions depend
#       on the active install.
#     - Used exclusively by install flows to keep exported wrappers concise.
#===============================================================================
sub _installDbSfw{
    my ($ctx) = @_;
    return 
       TAF::DatabaseSoftwareInstalls::DoInstall($ctx);
}

#===============================================================================
# _Run
#
# Purpose:
#     Execute all configured test cases against the active database server.
#
# Parameters:
#     $ctx : Framework context handle containing options, dirs, files, flags,
#            obj (framework object registry), and taf_var.
#
# Behavior:
#     - Executes test cases.
#     - Updates ctx->{obj} with run metadata.
#     - Returns subsystem result without modification.
#
# Returns:
#     OK    : all test cases executed successfully.
#     ERROR : one or more test cases failed.
#
# Notes:
#     Internal helper used by run flows.
#===============================================================================
sub _Run{
     my ($ctx) = @_;
     return ERROR if _EnsureInstallResolved($ctx) != OK;
     return TAF::Run::RunTests($ctx);
}

#############################################################################
# Module terminator
#############################################################################
1;