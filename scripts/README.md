# Repository scripts

This folder contains public build, packaging, smoke-check, and regression-test tools. The LO2 loader maintenance procedure is in [Updating local LO2](../docs/UPDATING-LOCAL-LO2.md).

## Internal-user scratch setup

The former `01_Metadata_Setup.apex` is split into `01_Metadata_Setup_01.apex` and `01_Metadata_Setup_02.apex`. Run them in order as separate Execute Anonymous transactions, after installing the bridge and the Lightweight SOAP Util dependency identified in the script headers. They automate the two-ECA internal-user test setup; review their parameters and sandbox-only notices before execution. The second script configures the Lightning Out/demo integration and produces test-client configuration. Keep generated OAuth configuration, secrets, and debug output under ignored local paths such as `.testdata/` and `.sfdx/`.

For the manual process, use [internal-user installation](../docs/INSTALL-INTERNAL-USERS.md). Community setup is separate and is not covered by this automation.

Local browser reproduction helpers and the generated browser loader copy live under ignored `.testdata/lo2/`; ad hoc Apex diagnostics live under `.testdata/apex/`; local SOQL queries/exports live under `.testdata/soql/`. They are not required for package creation or automated regression tests and are not distributed in the public repository. On this workspace, start the reproduction server with `.testdata/lo2/webserver.bat`.

For the release-candidate test matrix and active Node suite command, use [Packaging](../docs/PACKAGING.md#candidate-test-matrix). `Validate-PackageMetadata.ps1` checks disabled/public defaults, org-neutral credentials, configuration-field manageability and User/Admin/API permission boundaries. The historical `widget.test.mjs` references the removed Hello demo and is not an active regression suite.
