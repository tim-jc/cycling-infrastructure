# Recovery decisions and evidence

[Matched acquisition procedure](local-recovery-acquisition.md) · [Isolated restore](db4a-restore.md)

## Which recovery point is this?

- **Routine backup** runs on the Mac. Each of five native dumps has its own transaction. During concurrent writes, that is not proof of one cross-schema point. A routine success marker cannot certify matched recovery.
- **Matched acquisition** is an occasional owner-supervised operation. Under continuous exclusion, capture Admin, Raw, Reference, Silver and Gold with one dedicated, non-reconnecting MariaDB global read-lock holder. Bind the exact deployed application, migration files, database identity, native images, protected catalogue and representative invariants. Stage and credentials need separate custody.
- **Automated exclusion** was accepted as a design, not deployed. Infrastructure would control host admission and release; Platform would account for all direct and nested work, keep the protected interval read-only and finalise only after confirmed release. The existing local procedure instead uses an external acquisition record. It neither manufactures an Admin backup attempt nor advances routine freshness or retention.

## Rules that survive a failure

1. Close admission and positively drain all writers, including manual paths and surviving database sessions. A lock is not proof of drainage. Check the server instance, holder session and owned work. A PID, elapsed deadline or client exit alone proves none of these.
2. Keep the same holder through the ordered successful reads, closed registration, positive resolution and durable end attestation. Loss or uncertainty before attestation permanently invalidates the capture. No replacement dump, reconnect, relock or retry can repair it.
3. Distinguish **capture validity, work resolution, database release, package seal and maintenance exit**. Confirm release on the original session or positively establish termination and disposition. Never queue an unlock behind a blocked acquisition or kill by shared username. Keep exclusion on unresolved work. A resolved failure is still a failed capture.
4. Seal the exact inventory and retain the outer execution receipt. Verify trusted source and destination digests independently. Preserve originals; restore a working copy in isolation before bootstrap. Compare ledger, native definitions, settings, representative invariants and images. Checksums alone prove neither provenance nor application readiness.
5. Only the owner may reopen approved paths after resolution and acceptance. Preserve failed evidence and original custody until explicit release. Do not use routine retention to dispose of matched packages.

## Accepted evidence and limits

The qualification packages remain retrievable from the Infrastructure commits below. The directories are historical Git paths, not active checkout dependencies. Use `git archive COMMIT PATH` to recover a package privately. The detailed reports and failed attempts remain in those revisions.

| Decision | Accepted scope and source |
| --- | --- |
| FTWRL experiment, 6 December 2026 | [`4cb23e1c5ebab22341da642428b02cbff0c8dcf1`](https://github.com/tim-jc/cycling-infrastructure/commit/4cb23e1c5ebab22341da642428b02cbff0c8dcf1), `tests/evidence/be1b2-ftwrl/`. Synthetic MariaDB 11.8.8 ARM64 blocked tested writes and DDL; same-holder dumps restored. Holder loss produced inconsistent Raw/Gold despite zero dump exits. A definition wait exceeded the session timeout. Independent deadlines and continuity checks are essential. The owner checked both evidence inventories, not a second experimental run. No universal admission or replication claim. |
| Bounded exclusion design, 6 December | `fc61b938f13477f12029040151fcbd65815c02b9`; Platform interface review `0e7be52d0f4cc680f48f4b474f9e474ecb28ce50`. Design agreement only. Distributed supervision and automated enforcement remain deferred. |
| Capture core, 7 December | [`75c5bc399cec381a3759ca7286d9eedcf22d817e`](https://github.com/tim-jc/cycling-infrastructure/commit/75c5bc399cec381a3759ca7286d9eedcf22d817e), `tests/evidence/m1-maintenance-capture/`. The first run failed: cancelling a client did not immediately end the waiting server session. The corrected core verifies owned cancellation and bounded resolution. Owner acceptance covers disposable requalification, not a production run or independent experimental rerun. |
| Local acquisition | `8c05a0a` and application-root correction `8fb2fed7c144f86426953cbe3277ce8e9b5f85c2`. Synthetic local qualification established the external-record profile and exact deployed application layout. |
| Actual-estate rehearsal, 11 December | `159980a0f7a89c1b4222fb8aaf536e24bbc4a9f0`. Owner capture `20261211T114308Z`, matched Platform `7a877337924196558ceafaa89366300b12a5e9ab`, isolated DB.4A restore. All 13 metadata sections, 20 ledger entries, 50 tables, 19 final views and four triggers matched before bootstrap. Owner timings: capture/package 706 s, transfer about 112 s, restore 1,681 s; not a service guarantee. Offline review checked retained evidence, not production. |

The rehearsal established a recoverable baseline, not provider continuity or permission to transition. The later production change used a separate matched point; the post-213 recovery also required separate Stage custody. Infrastructure owns the capture and restore evidence. Platform owns admission, processing continuity and product acceptance. Keep the independently retained records outside Git.

## Direct disposable tests

The two Python suites remain directly executable. Use only a fresh, verified [DB.2 project](db-assurance.md) and a new private evidence directory. For each suite separately, set `M1_TEST_PROJECT` to its exact disposable project name (`db2-m1…`), `M1_TEST_OUTPUT` to that directory, and run `python3 -IB tests/test_maintenance_capture.py` or `python3 -IB tests/test_local_recovery_capture.py`. Without the explicit inputs the tests skip. Verify the scoped project before teardown; on failure retain the evidence and resolve owned work first. Never use a retained restore or production target.
