M1/M1.1 disposable qualification evidence — owner accepted 7 December 2026

Original M1 remains a failed run. M1.1 final run: 11 methods passed in 34.084 s.
No production operational acceptance is implied.

Verify this repository package: shasum -a 256 -c SHA256SUMS
qualification-evidence.tar.gz contains selected original text evidence, including
failure logs, diagnostic sequence, corrected/final results, state records,
client/options, restore verification and cleanup. It omits large synthetic dump
payloads, intermediate implementation duplication and empty diagnostic files.
Extract only into a new private directory; archive names are relative, no symlinks.

Complete originals are retained privately at:
/Users/tim/Documents/Cycling/audits/m1-maintenance-capture-20261207/
Five complete archives preserve failed run, original implementation, diagnostic,
intermediate corrected run and final qualification, including all synthetic dumps.
ORIGINAL-INVENTORIES.json identifies every original member, byte count and SHA-256,
plus each full archive's checksum/size. PRIVATE-RETENTION-SHA256SUMS verifies files
at that private retention root, not this repository directory. Original manifests
are unchanged inside archives. The intermediate corrected run had no prior manifest;
its closure-generated inventory is labelled accordingly. Do not claim otherwise.

Verify private retention with: shasum -a 256 -c SHA256SUMS at that private root.
After fresh extraction, verify original failed-run EVIDENCE_SHA256SUMS (66 entries),
original-implementation SHA256SUMS (five files), and final EVIDENCE_SHA256SUMS
(100 entries). Final implementation-SHA256SUMS is relative to its implementation/
subdirectory. Diagnostic and intermediate bytes are checked against the recorded
member inventories. These checks do not execute experiments.

QUALIFIED-IMPLEMENTATION-SHA256SUMS is the unchanged final five-file manifest.
Its four code/test paths match repository files. Its report path matches
qualified-report.txt here, rather than the subsequently owner-accepted closure
report in docs/. To verify the full original snapshot, extract the complete final
archive privately and use its implementation/ tree. Do not silently change scripts
or accepted experiment criteria to make reproduction pass.

Reproduction requires separate authority, unused db2-m1... project/output paths,
local isolated Docker Desktop, pinned MariaDB 11.8.8 ARM64 and the existing DB.2/
DB.4A interfaces. Current wrapper: tests/verify_maintenance_capture_disposable.sh.
Never execute into retained evidence paths. No production credentials/configuration,
actual SSH, production systemd, maintenance lockout or reboot qualification is supplied.
Historical absolute paths and source process IDs are provenance, not deploy settings.
No credential values/private production data were identified in selected text.
No evidence or temporary originals were deleted. Archive filesystem metadata was
normalized; member contents remain byte-identical. No experiments were rerun.
