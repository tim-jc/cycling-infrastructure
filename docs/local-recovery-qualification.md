# L2 — Local recovery acquisition qualification

7 December 2026. **L2 owner-accepted and closed within its synthetic scope.**
Baseline Infrastructure `75c5bc399cec381a3759ca7286d9eedcf22d817e`.
No production, real credentials, Platform modifications, Lima/spare-Pi work,
maintenance operations, Infrastructure/Platform commit or push were performed. Disposable synthetic Git commits were created only inside qualification evidence to exercise exact-revision binding. M2–M4 remain suspended.

Owner procedure: [local recovery acquisition](local-recovery-acquisition.md).
Subsequent actual-estate rehearsal: [L4 acceptance and closure](local-recovery-acceptance.md),
owner-accepted 11 December 2026. The synthetic results and historical gates below
retain their original scope; L4 records the separately resolved rehearsal gates,
actual timings and remaining transition/custody limitations. No synthetic evidence
is retrospectively promoted into production evidence.
This is the bounded owner-controlled maintenance profile, with an external record
instead of an Admin attempt. It is not the enduring BE.1 admission implementation.

## Exact implementation inventory

New:

- `scripts/local_recovery_capture.py`
- `scripts/local_recovery_source.sh`
- `scripts/local_recovery_metadata.sql`
- `tests/test_local_recovery_capture.py`
- `tests/verify_local_recovery_disposable.sh`
- `docs/local-recovery-acquisition.md`
- `docs/local-recovery-qualification.md`

Reconciled documentation only:

- `docs/bounded-recovery-point-contract.md`
- `docs/bounded-backup-platform-contract.md`
- `docs/architecture.md`

The original four M1 functional/test files remain unchanged. The new command imports
M1's Holder, streaming/compression loop, atomic persistence, gzip/size verification,
release and failure-resolution mechanics. The local adapter adds explicit host,
Unix Docker endpoint/container/image and DB-process identity, fixed native Linux
timeouts, scoped process-incarnation records and one-shot read registration/terminal
receipts. The Docker endpoint is pinned after checking the supplied context.
Container/image inspection is allowlisted, excluding runtime environment values.
No new user/grant, remote protocol, permanent service or general admission is added.

Fixed metadata records settings, five-schema inventory/engines, routine/trigger
catalogue, server-wide event inventory, ordered ledger and indexed representative
Admin/Raw/Reference/Silver/Gold samples, including Raw content fingerprint and Gold
peak/sample/calculation-version values rather than keys alone. Each result section is capped at 1000 rows;
overflow, untested engine, missing schema/catalogue or any persistent event refuses.
Metadata SQL statements have a five-second budget; the native metadata process has
10 seconds. Dumps have the supported `--max-statement-time` and independent native
TERM/KILL timeout. Process exit alone never establishes DB-session resolution.
Original-holder acknowledgement and a closed, successful, resolved read set are
required before durable source attestation and conditional release.

Matching app code is checked against an exact Git revision using an inert labelled
image container; migration material is retained and compared with every ledger row.
Exact native Platform and MariaDB image exports include configuration/rootfs identity
verification. DB.4A's five-dump manifest is separate from the whole package inventory.
A supervisor records worker exit zero and binds the final package/state hashes;
interrupted/partial candidates without that receipt cannot be verified as accepted.
No ordinary backup success/freshness, retention, Admin attempt or telemetry is written.

## Executable results

Environment: existing Docker Desktop, client/server 29.7.2, Linux ARM64 containers;
pinned MariaDB index `sha256:24e76fcec8c003a0362d0dd53f4806e7e79458d7fdeaf47437760e19496f5a9c`;
server `11.8.8-MariaDB-ubu2404`, aarch64; native dump client 10.19 from MariaDB11.8.8.
This is distinct from BE.1B.2's Mac dump client13.0.2 qualification. No extrapolation
of synthetic timings to the Pi or actual estate is made.

Final lifecycle/fault run: `/private/tmp/l2-qualification-q9/`, **7 methods passed
in 59.799 seconds**. After a verifier-only symlink guard, a fresh capture/restore and verifier counterexamples passed:
`/private/tmp/l2-qualification-q10/`, **2 methods passed in 19.077 seconds**.
The final catalogue then added a one-row Raw content fingerprint and Gold value/sample/calculation-version probes: q11 passed the same two end-to-end/guard methods in18.170s, `/private/tmp/l2-qualification-q11/`. This is the exact final implementation/profile. Unchanged fault mechanisms were not rerun for these verifier/catalogue refinements.

| Case | Evidence and disposition |
| --- | --- |
| Successful local capture | Five native dumps, source attestation, RELEASED/RESOLVED, both native image exports, external record, complete seal and successful outer execution receipt. q11 whole acquisition7.084s; dump stream intervals total1.199s. These small synthetic timings do not size production. |
| Native DB.4A restore | Unmodified shared restore into a fresh DB.2 target; complete fixed metadata equal before bootstrap, ledger/invariants/catalogue/definers equal; cross-schema view and routine execute correctly; Aria row restored. Trigger catalogue/definer preserved; no claim of a new exhaustive trigger-body assay. Original M1 functional trigger assurance remains retained. |
| Acquisition deadline | Actual independent table WRITE lock; external0.2s FTWRL acquisition deadline rejects. Own holder cancelled; unrelated blocker remains usable. INVALID/UNSEALED/RESOLVED/CANCELLED. |
| Capture deadline | Actual host gzip SIGSTOP with a shortened stream deadline; invalid, source cancelled/resolved and release established. This is a real stall; deadline shortened by the fixture. |
| Holder loss | Actual original holder/session close in the fault fixture. INVALID/UNSEALED/RESOLVED/LOST, never repaired by replacement. |
| Dump failure | Actual owned native dump process-group cancellation after data progress. INVALID, resolved and released. |
| Compressor failure | Actual gzip termination after progress. INVALID, resolved and released. |
| Disk/persistence | Injected ENOSPC and fsync exceptions. Invalid/unsealed; resolved/released where established. No physical Pi disk-full/filesystem fault was exercised. |
| Actual controller termination | Actual acquisition worker SIGKILL after native Reference process registration. Nonzero supervisor exit, no accepted package, same-directory restart refused. Explicit owner cleanup succeeds and records INVALID/RESOLVED with owned native receipts. |
| Native lifetime | Real unread native dump backpressure; native timeout budget2s, observed exit124, positive DB resolution and unrelated holder still usable. Whole q9 fixture observation7.473s includes a deliberate4s observation wait and Docker/status overhead; it is not timeout latency. |
| Unlaunched registration | A registered read lacking a native incarnation is unresolved; cancellation refuses. It is not optimistically cleared. The synthetic fixture is subsequently destroyed with its scoped DB.2 project; this is not a production recovery rule. |
| Matching failures | Wrong application image, changed migration checksum and persistent event all refuse. No ordinary backup/Admin effects. |
| Destination integrity | Working copy verifies; appended dump corruption refuses. No real Pi-to-Mac SSH transfer was performed. |
| Final verifier guards | Directory symlink, package.json/execution.json symlink, extra member, missing checksum row and failed execution receipt refuse. Remote Docker endpoint refuses before any Docker/network call. Original source package still verifies. |

Maximum observed final application transfer buffer49,152 bytes; M1's fixed bound
is65,536 bytes. This is not an RSS, kernel-pipe or Docker-buffer bound.

The unchanged M1 zero-exit/holder-loss coherence regression also passed: **1 method,
2.010 seconds**, `/private/tmp/l2-m1-coherence-regression/`. It deliberately suppresses
early liveness detection, actually loses the original holder and changes Gold;
five zero dump exits and mixed data still fail the original-session end check.
It is not a full repetition of BE.1B.2.

## Retained development history

q1–q5 remain failed qualification runs, not retrospectively promoted:

- q1: native dump rejected unsupported `--skip-reconnect`; candidate invalid/resolved/
  released. Returned to M1's qualified dump option family; no retry within acquisition.
- q2: capture/restore passed, but the test inspected an OCI image by classic config ID.
  Corrected the runtime-specific assertion; retained both identities/material.
- q3: holder-loss fixture before any dump launch hit conservative missing-record refusal.
  Added explicit one-shot native read registration/terminal accounting.
- q4: the stalled-destination fixture used a numeric macOS signal that did not stop
  gzip. The actual successful interval was coherent, but the qualification expectation
  failed. Replaced the fixture with portable SIGSTOP; no false attestation is claimed.
- q5: worker was killed between registration and native launch; cleanup correctly
  refused missing-incarnation ambiguity. Added a retained explicit refusal case and
  moved the running-worker interruption checkpoint to confirmed native registration.

q6 and q7 passed intermediate versions. q8 passed the native statement-limit version.
q9 passed the ownership-receipt version; q10 tested the final verifier guards and q11 the final Raw/Gold data/version probes. Both final refinements preserve the qualified lifecycle/fault mechanisms.
All run directories and available implementation snapshots remain under /private/tmp;
no temporary evidence was deleted. Native DB sessions were absent before each q1–q5
scoped fixture teardown; unresolved intent was never promoted as accepted capture.

## Evidence custody and reproduction

Persistent private retention:
`/Users/tim/Documents/Cycling/audits/l2-local-recovery-20261207/`.
It contains the complete final synthetic sealed package in `final-package.tar.gz`,
essential original text/results/implementation snapshots from all runs in
`qualification-text.tar.gz`, complete original-file hashes/sizes in
`ORIGINAL-INVENTORIES.json`, reproduction/retention notes and `SHA256SUMS`.
Large redundant intermediate dumps/images/corrupted copies are identified by hash
and retained in the original temporary directories, not duplicated in Git.
No claim of independent encrypted-volume, off-host retention or owner verification
is made. Retention checks were performed by Codex. The owner subsequently accepted
L2's closure and authorised its commit; no independent owner experimental rerun is claimed.

Each original root has a newly generated EVIDENCE_SHA256SUMS for retention. These
are post-run inventories, not independently witnessed historical manifests. Existing
sealed-package manifests remain unchanged, including deliberately corrupted copies
whose verification is expected to fail. Final code snapshots and implementation
checksums are retained with q11 and in the private text archive.

Reproduction requires fresh project/output identities and explicit authority:

```sh
bash tests/verify_local_recovery_disposable.sh db2-m1l2NEW /PRIVATE/NEW_OUTPUT
```

The harness is fail-fast, retains failed resources for inspection and performs only
scoped successful DB.2 teardown. Do not reuse preserved identities/paths. Successful
harness output is `L2_DISPOSABLE_QUALIFIED`. Native image tags created by the fixture
need scoped cleanup after evidence inspection; do not prune unrelated images/cache.
Existing M1 and BE.1B.2 repository evidence integrity is checked separately.

## L3.1 — Deployed application-root correction

7 December 2026, baseline `8c05a0a22c54dfae0c90fb27a8ff381d0616df89`.
Codex targeted synthetic execution passed. Separately, the owner accepted L3.1 at
`8fb2fed7c144f86426953cbe3277ce8e9b5f85c2`. This does not authorise L4.
L2's accepted evidence and its original `/app` fixture remain unchanged in retention.
The new fixed application root is `/opt/cycling-platform`; only the source path for
existing inert-container code comparisons changed. There is no filesystem discovery,
WorkingDir override or legacy fallback. Git revision, selected file byte equality,
exact R-tree membership, migration binding and image identity checks remain intact.

The synthetic Dockerfile now uses the deployed root. Two explicitly selected methods
passed in **19.622 seconds** on fresh DB.2 project `db2-m1l31root`:

- `LocalTests.test_09_application_root_correspondence`: exact-revision match succeeds;
  altered R content, missing required entrypoint and `/app`-only material refuse.
  Every inert comparison container is removed, including on refusal.
- `LocalTests.test_01_success_restore_copy`: successful five-database acquisition,
  source attestation/release/resolution, both matched native image exports and loads,
  sealed-package verification, working-copy verification and corruption refusal;
  unchanged DB.4A restores into fresh DB.2, with complete protected metadata equal
  before bootstrap and working native view/routine/Aria evidence.

Original execution evidence: `/private/tmp/l31-qualification-20261207/`.
Private retained package: `/Users/tim/Documents/Cycling/audits/l31-application-root-20261207/`.
The retained README gives exact commands, inventories, snapshot checksums, cleanup
and reproduction boundaries. No private production data is included. Synthetic
Git fixture commits establish exact-revision correspondence only; no Infrastructure
or Platform commit occurred. Existing L2 lifecycle/fault evidence was preserved,
not rerun: this correction does not change those mechanisms. M1/BE.1B.2 repository,
L2 private package and original L3 evidence checksums passed.

The identified L3 implementation blocker is resolved within this targeted synthetic
scope. Actual image matching and acquisition on the Pi remain unexecuted. The complete
[L3 readiness report and conditional L4 procedure](local-recovery-readiness.md)
preserve final image/configuration, drainage, custody, resource and owner-authority
gates. L4 was subsequently authorised and completed by the owner; its 11 December
rehearsal-only acceptance is recorded separately, without extending this synthetic scope.

## Historical pre-L4 gates and continuing boundaries

These were the pre-execution gates. The [L4 record](local-recovery-acceptance.md)
documents their separately accepted rehearsal disposition and remaining limitations;
they are not an assertion that the completed L4 exercise is still on hold.

- Pi Linux host/runtime, administrative credential/grant compatibility, exact deployed
  image/code/configuration, schema/query-plan and native client/options preflight.
- Actual estate dump/image sizes, free-space reserve/inodes, Pi CPU/RAM/I/O and approved
  acquisition/cancellation budgets; production-scale performance is unqualified.
- Actual owner-controlled maintenance across every writer/deployment/configuration path,
  transaction drainage, autonomous work and controlled schedule restoration.
- Explicit private Pi staging custody/encryption/exposure decision and OR.1 Mac custody.
- Actual verified SSH transfer and actual-estate DB.4A pre-bootstrap recovery acceptance.
- Production acquisition authority and, separately, D.6.3/transition execution authority.

No automatic crash resume, reacquisition, reboot persistence, distributed supervision,
general admission, automated maintenance reopening, rotation or new encryption service
is implemented. Unknown work remains unresolved and requires owner review. A hostile
privileged administrator and uninterruptible kernel/filesystem faults are not given
a hard userspace termination guarantee. Transition maintenance remains in force until
transition acceptance; a rehearsal acquisition's explicit maintenance exit is separate.
