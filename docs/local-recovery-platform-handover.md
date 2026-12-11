# Infrastructure–Platform reconciliation — L4 accepted recovery baseline

11 December 2026. For the Platform coordination conversation; no execution or
production transition authority. Infrastructure owner-accepted L4 within its
**rehearsal-only scope**. The [acceptance record](local-recovery-acceptance.md)
contains evidence provenance, measurements, limitations and custody obligations.

## Exact baseline available to Platform

- Recovery directory `20261211T114308Z`, capture UUID
  `1dac44be929645c794311c8776ad2fdc`, dump prefix `2026-12-11_114308`.
- Qualified acquisition tools `8fb2fed7c144f86426953cbe3277ce8e9b5f85c2`;
  closure reconciliation starts at Infrastructure
  `88a9f3243aaca8c0e08227424ae70c2279ff9b1d`.
- Matched deployed Platform Git revision `7a877337924196558ceafaa89366300b12a5e9ab`.
- Platform selected image
  `sha256:a3cca83922aadd208a29de6c2bf50c555ce39f80e18e76222f364107d449e1ba`;
  configuration digest
  `sha256:ea9f47e5de79cc4d32d8ee84597d9a6293034c51734c53d559c2a388058a033b`.
- MariaDB selected source image
  `sha256:efb4959ef2c835cd735dbc388eb9ad6aab0c78dd64febcd51bc17481111890c4`;
  configuration digest
  `sha256:39093ee431f9e8c7f0417504680467ad18b3da2c0c89789a758cea7554c76070`.
- Isolated Mac estate `db2-l420261211121100`, MariaDB 11.8.8 ARM64,
  pinned DB.2 index
  `sha256:24e76fcec8c003a0362d0dd53f4806e7e79458d7fdeaf47437760e19496f5a9c`,
  six schemas, internal network, no published ports or production/provider credentials.

Private Mac root `/Users/tim/Recovery/cycling/` holds the sealed original
`20261211T114308Z/`, separate verified working copy `working-20261211T114308Z/`,
operational/acceptance evidence `l4-maintenance/` and qualified snapshot
`tools-8fb2fed7c144f86426953cbe3277ce8e9b5f85c2/`.
The production original remains `/home/tim/recovery/20261211T114308Z`;
this handover does not authorise production access. Preserve the isolated estate,
recovery copies and evidence unchanged until an explicit Platform work commission
specifies permitted mutations and further evidence custody.

## Agreement offered for reconciliation

1. Infrastructure accepts the rehearsal production recovery baseline: continuous
   protected five-database capture, successful outer receipt, resolved/released
   source work, sealed package, actual transfer and unmodified DB.4A restoration.
   Stage was excluded from capture/restore. Acquisition/packaging took 705.856 s,
   SCP approximately 112 s and DB.4A restoration 1681.40 s (owner observations,
   not a recovery SLA).
2. The sealed **external acquisition record replaces the ordinary backup-attempt
   record for this specific acquisition only**. No routine Admin attempt was
   manufactured, freshness advanced or retention run. Genuine captured/restored
   Admin records remain unchanged; their historical operational state must not be
   relabelled as a new routine-backup success.
3. All 13 protected metadata sections matched exactly before bootstrap, including
   20 ledger entries and 69 objects. The saved strict native extraction pairs match
   all 50 table, 19 final view and 4 trigger definitions. These are bounded data
   invariants and textual definition evidence, not exhaustive data or functional tests.
4. Native Platform and MariaDB exports loaded successfully into the existing local
   image store. Recorded checks establish Linux/ARM64, selected-ID resolvability
   and layer equality; selected IDs and configuration digests are distinct. No
   empty-store claim, application start or fresh post-load configuration-digest
   assay is inferred from the retained fields.
5. The verified isolated estate and matching application material are available for
   **Platform's separately authorised D.6.3 Stage 2 work**. Platform retains authority
   for actual-estate transition validation, rollback rehearsal and overall D.6.3
   acceptance. Infrastructure completion alone does not commission those activities.

## Platform checks to identify explicitly before further work

Platform should confirm the exact D.6.3 design/revision and candidate transition
material against the older matched deployed revision above; review the 20-entry
ledger/schema baseline and the unchanged genuine Admin operational records. Record
any additional required baseline, dependency, Stage reattachment/continuation,
transition or rollback checks and their authority rather than assuming they passed
in L4. Preserve a verified starting point before any permitted estate mutation.

No application bootstrap, migration, repair, OAuth/provider recovery, historical
transition or broader rollback acceptance has occurred. Explicitly identify provider
account continuity/completeness, secure runtime secret delivery, operating-mode,
resource and other existing Platform readiness obligations that remain applicable.
Do not supply production credentials to the isolated estate merely because image
and database fidelity passed. The routine Grafana consumer/Admin authority boundary
and the enduring BE.1 contracts are unchanged.

**D.7 requires a fresh rollback acquisition under its own continuous maintenance
boundary.** Production maintenance ended at the owner's confirmed 12:02:13 UTC on
11 December; this rehearsal point cannot substitute for the D.7 rollback point.
No production transition or deployment is authorised.

## Custody and remaining owner decisions

Temporary Pi plaintext staging was explicitly accepted. Mac custody is outside
iCloud-synchronised Documents, FileVault enabled, directories private, Time Machine
disk disconnected for temporary custody. Owner must decide longer-term retention,
backup/sync exposure on reconnection, access and Pi copy lifetime before changing
that arrangement. Do not delete, move or prune material or tear down DB.2 under
this handover. Operational maintenance exit was owner-confirmed, not automated;
explicit launchd enabled overrides may differ from earlier override absence.
M2–M4 remain suspended, not abandoned. No additional implementation, recovery testing,
D.6.3 or D.7 work is authorised by this document. Return Platform's explicit
compatibility/dependency disposition to Infrastructure for reconciliation.
