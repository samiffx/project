# Upstream review — 2026-11-27

Review date: **November 27, 2026, Asia/Bangkok**. Commit and release timestamps
in the inventory below are **UTC**. This records the observed source revisions,
selective integrations and verification limits; it is not a wholesale upstream
merge or a new device-compatibility claim.

## Sources and method

- The 14-repository inventory was collected through GitHub repository/commit
  and latest-release APIs and saved as the task's
  `upstream-review/repository-heads.json`. A default-branch HEAD and a latest
  published release are separate observations and can point at different code.
- Public source comparisons use isolated review checkouts. No `git pull`,
  remote merge or upstream application identity replaces the 5013 working tree.
- GitHub's API returned HTTP 404 for `quangbaong/5013`, but
  `git ls-remote origin HEAD` independently returned
  `0573a73fda2b24b1855e6c64d979158b17d970ff`, matching local HEAD. Its UTC commit
  date below comes from that matching local commit object.
- `git ls-remote --tags origin` independently confirmed the available 5013 tag
  `v3.2.17` at `f38512ee1f350049f76e68f62178fa2f8c807174`. This is a Git tag
  observation, not verification of a latest published GitHub Release.
- HTTP 404 for a latest-release endpoint is recorded as unavailable; it does
  not establish that a repository has never published a release. Access errors
  are not evidence that the corresponding source is unchanged.

## Observed repository inventory

| Repository | Observed default-branch commit | Commit date (UTC) | Latest release returned / available tag | Release publication (UTC) |
| --- | --- | --- | --- | --- |
| [quangbaong/5013](https://github.com/quangbaong/5013) | `0573a73fda2b24b1855e6c64d979158b17d970ff` — Git HEAD verified | `2026-11-20T09:32:25Z` | Git tag `v3.2.17`; release API 404 | Unverified |
| [QuinnTang74/3106](https://github.com/QuinnTang74/3106) | Unverified — API/Git access unavailable | Unverified | Current release unverified; historical cached `v3.2.8` noted below | Unverified |
| [kolbicz/WQFiles](https://github.com/kolbicz/WQFiles) | [`d4aae98ca01d416ea23c60a9fe5c074b5b810798`](https://github.com/kolbicz/WQFiles/commit/d4aae98ca01d416ea23c60a9fe5c074b5b810798) | `2026-11-26T15:13:51Z` | [`v0.9.30`](https://github.com/kolbicz/WQFiles/releases/tag/v0.9.30) | `2026-11-26T11:23:07Z` |
| [Mak5er/AirCard-iOS](https://github.com/Mak5er/AirCard-iOS) | [`40640c4d827aeab8d798285b57d24fcf6be070d0`](https://github.com/Mak5er/AirCard-iOS/commit/40640c4d827aeab8d798285b57d24fcf6be070d0) | `2026-10-05T19:44:02Z` | [`v1.3.2`](https://github.com/Mak5er/AirCard-iOS/releases/tag/v1.3.2) | `2026-10-04T12:22:53Z` |
| [jailbreakdotparty/Erosion](https://github.com/jailbreakdotparty/Erosion) | [`642c5d7f46a7273f9280fc83d2c449b60bc9adfd`](https://github.com/jailbreakdotparty/Erosion/commit/642c5d7f46a7273f9280fc83d2c449b60bc9adfd) | `2026-11-26T19:36:03Z` | [`0.3.1`](https://github.com/jailbreakdotparty/Erosion/releases/tag/0.3.1) | `2026-11-10T04:44:50Z` |
| [forcequitOS/worse_query](https://github.com/forcequitOS/worse_query) | [`d1540e20cd82b974d891e0551ced6d6aeb570ac2`](https://github.com/forcequitOS/worse_query/commit/d1540e20cd82b974d891e0551ced6d6aeb570ac2) | `2026-11-08T20:05:52Z` | Latest-release endpoint 404 | Unavailable |
| [YangJiiii/3105](https://github.com/YangJiiii/3105) | [`a72617ed4c764a65d8aac1e91aca95231e72a2cb`](https://github.com/YangJiiii/3105/commit/a72617ed4c764a65d8aac1e91aca95231e72a2cb) | `2026-09-14T06:53:56Z` | [`v2.0`](https://github.com/YangJiiii/3105/releases/tag/v2.0) | `2026-09-14T06:18:20Z` |
| [huamidev/GestaltX → huami1314/GestaltX](https://github.com/huami1314/GestaltX) | [`311f78999d9f5f062f7e3b4c6374684782be5382`](https://github.com/huami1314/GestaltX/commit/311f78999d9f5f062f7e3b4c6374684782be5382) | `2026-11-17T02:00:13Z` | [`v1.1.1`](https://github.com/huami1314/GestaltX/releases/tag/v1.1.1) | `2026-11-13T16:46:05Z` |
| [H4CNPE/YumEdit](https://github.com/H4CNPE/YumEdit) | [`a8adb9735ed498fefa8bbbf60658159c677f9b4b`](https://github.com/H4CNPE/YumEdit/commit/a8adb9735ed498fefa8bbbf60658159c677f9b4b) | `2026-11-22T23:07:58Z` | [`v1.4.0`](https://github.com/H4CNPE/YumEdit/releases/tag/v1.4.0) | `2026-11-21T08:46:26Z` |
| [Kianuni/Erosion-CN](https://github.com/Kianuni/Erosion-CN) | [`094df45ddaedb044385ada4a4bf0f22e6a6252cb`](https://github.com/Kianuni/Erosion-CN/commit/094df45ddaedb044385ada4a4bf0f22e6a6252cb) | `2026-11-25T03:13:12Z` | [`v1.0.7`](https://github.com/Kianuni/Erosion-CN/releases/tag/v1.0.7) | `2026-11-25T03:13:04Z` |
| [hseons/WQManager](https://github.com/hseons/WQManager) | [`42d65b4142fdf8884f04c6623575b2d944589c86`](https://github.com/hseons/WQManager/commit/42d65b4142fdf8884f04c6623575b2d944589c86) | `2026-11-18T11:48:36Z` | [`v0.5.0`](https://github.com/hseons/WQManager/releases/tag/v0.5.0) | `2026-11-18T11:48:53Z` |
| [bebound/AltGallery](https://github.com/bebound/AltGallery) | [`57c9aef1170e13b5f1c4d4aaaeb7ef215ca1e30a`](https://github.com/bebound/AltGallery/commit/57c9aef1170e13b5f1c4d4aaaeb7ef215ca1e30a) | `2026-11-26T06:00:13Z` | Latest-release endpoint 404 | Unavailable |
| [0xjohnnydev/3105](https://github.com/0xjohnnydev/3105) | [`90ab4dd35823d58de10e6b8b78236e0e7e1ad32b`](https://github.com/0xjohnnydev/3105/commit/90ab4dd35823d58de10e6b8b78236e0e7e1ad32b) | `2026-08-15T08:30:39Z` | Latest-release endpoint 404 | Unavailable |
| [0xjohnnydev/FilzaSlop](https://github.com/0xjohnnydev/FilzaSlop) | [`9e8867bb031eea5649fa881e2ebf26ae03ca2a3b`](https://github.com/0xjohnnydev/FilzaSlop/commit/9e8867bb031eea5649fa881e2ebf26ae03ca2a3b) | `2026-08-28T05:22:10Z` | [`v1.2.0`](https://github.com/0xjohnnydev/FilzaSlop/releases/tag/v1.2.0) | `2026-08-28T05:22:41Z` |

## 3106: access limitation and existing pins

The [3106 repository](https://github.com/QuinnTang74/3106), its repository and
release APIs, and HTTPS `git ls-remote` were unavailable during this review
(HTTP 404 / "Repository not found"). The configured Git credential helper did
not provide access. A noninteractive SSH probe stopped at host-key verification;
host verification was not bypassed. No inaccessible source was substituted or
imported, and no current full HEAD, current tag or UTC publication timestamp is
claimed for this repository.

The existing 5013 integration remains pinned to
[`7ea02d11a13b55fa43afd744637773c9c7d07aa1`](https://github.com/QuinnTang74/3106/tree/7ea02d11a13b55fa43afd744637773c9c7d07aa1)
(`v3.2.7`), with the older UI/scan reference
[`ece4b421e0d1c7c01ded76baed241e9a925c4c1d`](https://github.com/QuinnTang74/3106/tree/ece4b421e0d1c7c01ded76baed241e9a925c4c1d).
See [the 3.2.7 integration record](UPSTREAM_3.2.7_INTEGRATION.md),
[UI integration](UI_3106_INTEGRATION.md) and [scan integration](SCAN_INTEGRATION.md).

Search-indexed primary [GitHub release notes](https://github.com/QuinnTang74/3106/releases)
from several days before this review show `v3.2.8`, build 33, short commit
`63eadc0`, with a release-note date of November 20, 2026. A cached README also
mentions build 34 beta. These are historical cached observations, **not current
HEAD verification**; a full commit hash and exact UTC release time were not
available. Reported changes concern access-cache recovery, region/CacheData
handling and update prompts. No code was ported from those inaccessible changes.
Backend, exploit and hardware-configuration changes were excluded from this
UI/file-reliability update. Existing bounded plist/date, SQLite-sidecar and
permission-read retry fixes are already documented in the 3.2.7 integration.

## Selective integrations

### WQ Files: installed-app identity compatibility

- Compared against WQ Files `v0.9.30`, default-branch revision
  `d4aae98ca01d416ea23c60a9fe5c074b5b810798`. The compatibility change is
  informed by [commit `f89f5fb75dbc3e70726dec1c32965ee886b1b506`](https://github.com/kolbicz/WQFiles/commit/f89f5fb75dbc3e70726dec1c32965ee886b1b506).
- Structured container metadata, LaunchServices records and patch validation
  now accept safe single-label bundle identifiers, while retaining ASCII,
  component, path and UUID checks. The unstructured raw-byte candidate sweep
  still requires a dot so ordinary words do not become app-identity probes.
- The local catalog cache version advances from 2 to 3 so previously omitted
  installed apps can be discovered again. Production-function regressions
  were added to the existing policy suite in `Tests/main.swift`.
- The upstream stale `.app` path fix does not require a parallel port here:
  5013 does not consume the stored `bundlePaths` hint as an installed-app path.
  UIKit-specific row/header repairs also do not map to this SwiftUI interface.

### WQ Files: conservative SQLite family protection

- The data-loss case is documented in
  [commit `3ab7cec6fa77f64b190f6ea2cc146365d2edc371`](https://github.com/kolbicz/WQFiles/commit/3ab7cec6fa77f64b190f6ea2cc146365d2edc371)
  and the `v0.9.30` release notes: renaming a copied database for Keep Both
  without consistently renaming its sidecars can attach them to another DB.
- 5013 uses a conservative local adaptation: unsafe individual database or
  companion-file mutations are refused, with a localized instruction to
  transfer the containing folder. Database identity comes from a bounded
  SQLite-header probe; a filename extension alone is insufficient.
- This is a preflight guard, not a new atomic database-family transaction
  engine or a guarantee against another process modifying files concurrently.
  `Tests/run_sqlite_family_tests.py` exercises the production file service
  with temporary real SQLite-family files on a supported Swift host.

### GestaltX: backup metadata identity and path validation

- Inspired by [GestaltX commit
  `4583b2788e6fecc056ea310b4ce76b1962be55de`](https://github.com/huami1314/GestaltX/commit/4583b2788e6fecc056ea310b4ce76b1962be55de),
  adapted to 5013's per-directory `record.json` and manifest layout.
- Restore/delete resolve the authoritative manifest record and reject
  mismatched caller metadata. Payload paths and metadata must identify the
  expected record inside the backup root; absolute/traversal paths,
  symlinked components and duplicate identities are refused.
- Deletion removes only the verified record's files and an empty leaf
  directory. Automatic retention uses the same validation and protects
  records involved in an active restore. Original backup bytes must not be
  replaced merely because their manifest or metadata became unreadable.
- Native regressions are in `Tests/run_backup_identity_tests.py`. They remain
  unexecuted on this Windows host; source review is not a runtime-test pass.

### AirCard and unchanged source pins

The observed AirCard HEAD exactly matches the existing AirLift pin
`40640c4d827aeab8d798285b57d24fcf6be070d0`. No native library, ABI, artifact
hash or dependency pin was changed. The observed 0xjohnnydev/3105 and
0xjohnnydev/FilzaSlop HEADs also match their previously documented review pins.

### AltGallery catalog compatibility and detail images

- Reviewed the immutable
  [`all-apps.json` at `57c9aef1170e13b5f1c4d4aaaeb7ef215ca1e30a`](https://github.com/bebound/AltGallery/blob/57c9aef1170e13b5f1c4d4aaaeb7ef215ca1e30a/all-apps.json):
  601,064 bytes, 104 apps. The existing source URL already receives catalog
  updates dynamically; replacing the default repository or bundling this
  snapshot was unnecessary.
- `AltStoreSourceAdapter.swift` now maps supplied screenshots into the existing
  detail gallery, accepts only HTTPS image/icon URLs, caps screenshots at 12,
  and rejects negative sizes before conversion to `UInt64`.
- Regression cases were added to the existing `Tests/main.swift` suite for
  screenshots, unsafe URLs, the cap and negative sizes. Native runtime execution
  remains pending on a supported Swift host; source/static checks are not
  described as passed runtime tests.

## Verification limits and provenance

The new text-file harness compiles the production `TextFileService.swift` with
small grant/backup adapters; it does not simulate a successful exploit or prove
the backup engine. On this Windows host, `python Tests/run_text_file_tests.py`
exits nonzero with **"Swift is required for the native text-file service tests;
no tests were run."** The macOS CI workflow invokes that harness separately.
Full Xcode compilation, native editor interaction and physical-device checks
remain required; a source parser cannot establish those outcomes.

5013's existing `LICENSE` and [NOTICE.md](../NOTICE.md) continue to govern source
and adapted code. Retain upstream attribution and exact revision links for any
copied or adapted implementation. Existing notices identify GPL-3.0 /
GPL-3.0-or-later components and the separately MIT-licensed pinned AirLift
dependency; this review does not relicense them. Device support boundaries,
patch safeguards, signing requirements and the 5013 app identity are preserved.
