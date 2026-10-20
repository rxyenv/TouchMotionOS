# Repository analysis

Reviewed on 2026-10-13. This is a source review of the current checkout, not a certification that the deployed system builds or runs. No application source was changed.

## Scope and coverage

The initial checkout contained 194 tracked files, 182 UTF-8 text files with 27,750 lines, and 12 binary files. Handwritten Dart accounts for 6,276 lines, Python for 864 lines, and SVG artwork for 12,236 lines. Binary files are four PNGs, six fonts, one compiled Python cache, and one PDF.

All application source files, native runner files, Nix modules, scripts, and tests were inspected. Localization implementations were inspected and catalog keys checked programmatically. All tracked files were read by the inventory pass, with SHA-256, size, line count, and applicable structural validation recorded in [repo-analysis-inventory.json](repo-analysis-inventory.json). Lockfiles and artwork received structural/data checks; those checks are not a manual semantic audit of every vector coordinate, third-party dependency, or translated phrase. PNG/font signatures were inspected, but image rendering, font coverage, and PDF contents were not reviewed. The tracked `.pyc` was inventoried rather than executed or decompiled.

This distinction matters for the request to analyze every line: the report covers every application code file, but does not claim that programmatically reading a file proves each line correct. Ignored tool state, Git internals, external dependency source, and absent game binaries are outside this repository source review.

## Architecture

The system is a Linux kiosk appliance with a Flutter frontend, Rust platform utilities, Python services, and NixOS provisioning.

| Component | Responsibility | Current state |
| --- | --- | --- |
| `launcher/lib/main.dart` | App theme, startup gate, 18-page onboarding | Initial settings, remote gate, language/Wi-Fi, then 16 illustration slides |
| `launcher/lib/screens/` | Login, patient profile, library, store, settings | Store integration exists; patient and care flows are placeholders |
| `launcher/lib/gamepad_navigator.dart` | Input normalization and Flutter focus navigation | Xbox-style mappings; all physical keyboard events consumed globally |
| `launcher/lib/store_client.dart` | Newline JSON over Unix socket | Shared client with incomplete reconnect/error semantics |
| `platform/crates/network/` | Interface status and wpa_supplicant control | sysfs/getifaddrs detection, Wi-Fi scan/connect/forget |
| `platform/crates/store/` | Downloads, extraction, manifest, launch validation | Concurrent tasks; launch performed by frontend using steam-run |
| `backend/` | Catalog, device check-ins, archive thumbnails | SQLite plus three public manifests with bundled fallback |
| `Server/PythonServer.py` | Camera pose detection, UDP frames/joints | Start/stop/health API; calibration/config models incompletely exposed |
| `os/modules/services/tomoro-remote-setup.py` | Root-owned Bluetooth pairing | Loopback HTTP endpoint backed by bluetoothctl |
| `os/` | Installation, kiosk, services, A/B updates | ESP, two 16G root slots, shared `/data` |
| `games/dashlands/` | Unity packaging | Developer-specific external source path; not a portable package |

## Highest-priority findings

### 1. High: pose and catalog services compete for port 8000

Locations: `Server/PythonServer.py:367`, `os/modules/services/tomoro-store.nix:17`, appliance and VM service imports.

The pose service binds `0.0.0.0:8000`, while catalog binds `127.0.0.1:8000`. Both are enabled in the same OS configurations. With normal exclusive binding, whichever starts second cannot bind. A running pose service also makes `/catalog` unavailable at the frontend's configured address. Assign separate ports and explicit service URLs, then test both health and catalog endpoints together.

### 2. High: production appliance enables a known root SSH password

Locations: `os/modules/system/debug-ssh.nix:3`, `os/hosts/appliance/default.nix:13`.

The appliance imports an SSH configuration allowing root password login and setting the initial password to `tomoro`. This is not restricted to the VM configuration. Replace it with per-device credentials or authorized keys and gate debug access separately. The VM documentation also specifies root/password access, while its `initialHashedPassword = null` override merits verification against the evaluated user configuration.

### 3. High: A/B updates do not preserve most user state

Locations: `os/hosts/appliance/default.nix:42`, `os/modules/services/tomoro-store.nix:25`, `platform/crates/store/src/main.rs:35`, `launcher/lib/onboarding_state.dart:15`, `launcher/lib/session.dart:29`.

Only `/data` is shared across slots. Games and the store manifest use `/var/lib/tomoro`, catalog uses `/var/lib/tomoro-catalog`, pose model uses `/var/lib/tomoro-server`, and launcher preferences/markers use the user's home. No bind mounts or relocation carry these paths into the new slot. Switching slots therefore presents missing games/settings even though the old slot retains them; later formatting that slot destroys them. Move persistent state to `/data` or bind-mount it, including Wi-Fi and Bluetooth state if bonds/network credentials must survive updates.

### 4. High: simultaneous installs can lose manifest entries and corrupt archives

Locations: `platform/crates/store/src/main.rs:115`, `:134`, `:261`, `:414`.

Each install is independently spawned. Different games can read the same manifest and subsequently overwrite each other's additions. The file is written directly, so interrupted writes can leave invalid JSON, which `read_manifest` silently treats as an empty library. Repeated installs of the same game share the `.part` file and extraction directory. Add per-game exclusion, serialized manifest updates, and atomic replacement with durability appropriate to appliance shutdowns.

### 5. High: upgrades overwrite the working game before validation finishes

Location: `platform/crates/store/src/main.rs:201`.

Archives extract directly into the live game directory; ZIP uses overwrite mode. An invalid or interrupted update can damage a previously working installation while its old manifest entry remains. Removed upstream files also remain locally. Extract into a fresh staging directory, validate it, and replace the installation only after success.

### 6. High: first-time Wi-Fi password entry conflicts with input policy

Locations: `launcher/lib/main.dart:38`, `launcher/lib/screens/settings_screen.dart:544`.

Startup opens SettingsScreen, whose secured-network password dialog uses a regular TextField. Physical keyboard events are consumed and no controller keyboard is provided there. The later Wi-Fi onboarding screen has an on-screen keyboard, but it is not reused by initial settings or normal settings. Reuse a controller-accessible password component in all flows. Actual Irusu HID event delivery also needs testing because only gamepad events are mapped.

### 7. High: completing onboarding removes the remote gate

Locations: `launcher/lib/main.dart:155`, `launcher/lib/screens/slide16.dart:49`, `launcher/lib/remote_gate.dart:48`.

Slide16 replaces the startup route, which owns RemoteGate, with OrganisationScreen. On that first completion, pairing/disconnection checks disappear. Subsequent profile/home routes are pushed above the root gate, so replacing its child with a reconnect screen does not cover those routes. Put the gate above the navigator or use a persistent overlay so it can guard every patient-facing route. Verify state retention: replacing the gate's child can dispose onboarding rather than preserve the user's place.

## Additional correctness and reliability findings

| Priority | Location | Finding and action |
| --- | --- | --- |
| High | `Server/PythonServer.py:311` | Start/stop endpoints mutate global camera/pose/thread state without a lock. Concurrent starts can create multiple workers; stop forgets a worker after a two-second join even if it is alive. A restart can reactivate the old loop and race camera closure. Serialize lifecycle transitions and retain the worker until termination. |
| High | `Server/PythonServer.py:293`; `Server/requirements.txt` | Debug defaults to true, but both listed OpenCV distributions are headless. The loop calls `imshow`; the resulting exception is caught repeatedly, and `destroyAllWindows` is also called during shutdown. Use headless-safe defaults and one OpenCV distribution. |
| Medium | `Server/PythonServer.py:296` | Escape breaks the loop without clearing `tracking_active`, so `/health` reports running and `/start` refuses to restart. Clear state in a cleanup/finally path. Camera-open failures also leave pose/camera resources requiring cleanup. |
| Medium | `Server/PythonServer.py:65` | `reference_recording` never becomes true, and ConfigUpdate has no endpoint. Reference calibration/PCK and runtime configuration are unavailable through the API. Implement the intended control endpoints or remove unsupported capabilities. |
| High | `platform/crates/store/src/main.rs:134` | Game IDs are used as path components without enforcing a safe single-component identifier. Metadata ID equality is not path validation. Reject separators, absolute paths, dot components, and unsafe IDs before constructing archive/directory paths. Exploitability depends on catalog control; the default catalog has fixed safe IDs. |
| Medium | `platform/crates/store/src/main.rs:205` | ZIP name screening is useful, but extraction is delegated to unzip into an existing directory; link targets and existing symlinks are not explicitly constrained by this code. Test crafted symlink archives and extraction across versions before treating this as a complete containment boundary. Launch path canonicalization does not validate extraction writes. |
| Medium | `platform/crates/store/src/main.rs:141` | No explicit request deadline, download size limit, extracted size limit, checksum/signature, disk-space check, or download concurrency limit. A stalled server or oversized archive can tie up work or fill the system slot. Apply resource limits and verify artifacts. |
| Medium | `platform/crates/store/src/main.rs:366` | The reader is detached from the event-forwarding task. Client EOF does not wake the writer, which holds a sender and can wait indefinitely. Tie both halves to a shared cancellation/disconnect lifecycle. |
| Medium | `platform/crates/store/src/main.rs:433` | The documented cancel command is a no-op. Either implement cancellation and cleanup or explicitly remove it from the supported protocol. |
| Medium | `launcher/lib/store_client.dart:25` | Initial connection failure has no retry; retries after disconnect stop if the next attempt fails. Commands silently disappear with no socket, and reconnect does not replay list or recover install state. Return errors and implement bounded reconnect/state synchronization. |
| Medium | `launcher/lib/screens/store_screen.dart:40` | Install state belongs to a disposable tab. Switching tabs/restarting loses in-progress state; reconnect or event loss can leave a spinner indefinitely. Keep jobs in a shared model and query daemon state. |
| Medium | `launcher/lib/screens/library_screen.dart:50` | The launch guard is cleared when a path arrives, before the child process exits, permitting repeated launches. Maintain process ownership through exit and define one-game-at-a-time behavior. |
| Medium | `platform/crates/network/src/lib.rs:307` | Reconnecting deletes and saves the prior SSID entry before replacement succeeds. A wrong password therefore destroys a valid saved configuration. Stage replacement and preserve/restore the old network on failure. |
| Medium | `platform/crates/network/src/lib.rs:328` | Success checks only COMPLETED, not the selected network ID; save_config failure is ignored. A return value can claim persistence without it. Check target association, handle persistence errors, and restore other network enablement on failure. |
| Medium | `platform/crates/network/src/lib.rs:235` | Command error text includes arguments, including PSK for set_network. That error reaches JSON/UI. Redact secrets; also avoid placing Wi-Fi passwords in publicly observable process arguments where feasible. |
| Medium | `platform/crates/network/src/lib.rs:311` | SSID/PSK quoting escapes quotes but not backslashes; scan SSIDs are trimmed and supplicant escape sequences are not decoded. Some valid network names/passwords cannot round-trip. Use a defined supplicant encoding and validate supported security modes. |
| Medium | `launcher/lib/remote_service.dart:39`; remote setup Python `:71` | Client pairing timeout is 45 seconds, while pair_with_agent alone can take 55 seconds plus subsequent info and device scan. Client can report failure while server succeeds. Coordinate total deadlines and expose job/status recovery. HttpClient cleanup must also happen in finally on timeout/error paths. |
| Medium | `os/modules/services/tomoro-remote-setup.py:25` | Threaded pairing requests share one temporary filename and mutable Bluetooth state without serialization. Concurrent requests can race state writes and old-bond removal. Validate a MAC structurally, bound request bodies, and serialize replacement. Subprocess timeouts currently escape request handling. |
| Medium | `backend/main.py:106` | Catalog reads each remote manifest and HEAD sequentially, up to six eight-second operations. Every thumbnail route also re-fetches metadata before the cached thumbnail lookup. Add a time-based manifest cache, concurrent bounded refresh, and separate metadata lookup from thumbnail refresh. |
| Medium | `backend/main.py:63` | Cache is memory-only and fresh manifests validate only three required fields; malformed names or unexpected metadata types can still break sorting and consumers. Validate the full adapted schema and define persistent fallback semantics. |
| Low | `backend/db.py:8` | SQLite connection context managers commit/rollback but do not explicitly close connections. Use explicit closing for prompt resource release; review contention for device check-ins under load. |
| Medium | `launcher/lib/session.dart:22` | Locale is never persisted. Completed onboarding boots in English regardless of the user's previous choice. Load/store locale alongside other persistent preferences. |
| Medium | `launcher/lib/screens/physio_screen.dart:17` | Booking/consultation shows a message saying the physio will be notified, but no request occurs. Login accepts fixed OTP 0000 and patient/profile content is static. Label demo behavior honestly until backed by actual services. |
| Low | `launcher/lib/screens/slide*.dart`, store/remote/Wi-Fi screens | Slides embed text in SVG/PNG, and many other screens hard-code English. Switching locale does not translate these flows despite complete ARB key sets. Extract visible text and provide semantics for illustration-only pages. |
| Low | `launcher/lib/screens/settings_screen.dart:597` | Fixed-height settings sections leave a constrained network area; long translations/small displays can overflow. Test 720p, 1080p, non-16:9, and each language; scroll the entire settings content where necessary. |


## Build, packaging, and update risks

1. **Likely appliance/installer flake source-boundary failure.** Root flake exports the appliance/ISO configurations from the nested `./os` flake, but their modules refer to `../../../launcher`, `../../../platform`, and `../../../Server`. Those sibling directories are outside the nested flake source. The root-defined VM explicitly solves that boundary only for VM. Define all source-consuming configurations with the root source available and verify root appliance, both slots, and ISO evaluations. This is a static diagnosis; Nix was unavailable for confirmation.
2. **Runtime Python installation undermines offline/reproducible provisioning.** `python-server.nix` pip-installs unpinned packages on first boot and requires setup success before starting pose service. A prebuilt offline ISO does not therefore provide a ready offline pose service. Package dependencies in the closure, including the model if offline startup is required. Marker keys account for requirements content, but not Python ABI or package-resolution changes.
3. **Evaluation-time derivation file hashing.** The setup marker hashes `serverSrc + "/requirements.txt"`, a derivation output, rather than the repository file. Review whether this introduces import-from-derivation and evaluation restrictions for the intended build workflow; hash the source requirements directly.
4. **OTA does not validate the closure's root slot before formatting.** `tomoro-update` determines the inactive partition but trusts the caller to supply its matching closure. Passing an A closure while updating B produces a boot entry whose system expects A. Validate slot identity and target mount state before any formatting. Also test interrupted ESP writes and boot fallback; neither was exercised here.
5. **Installer validation is thin.** There is an explicit destructive confirmation, but no minimum-size preflight, mounted-device protection, installation-media exclusion, or full failure cleanup. Test on disposable disks; do not run installer/update scripts on the review host.
6. **Dashlands package is not portable.** `games/dashlands/default.nix:26` points at `/home/aman/Repos/TouchMotionOS/...`, which also differs from this checkout's path. Replace with a reproducible source/artifact input.
7. **Simulator guidance names an absent target.** `tools/simulator/run.sh` says to build `nixosConfigurations.live`; outputs contain vm/iso/appliance targets. Its default ISO selection also fails early when result/iso does not exist. Align it with documented VM outputs and avoid constructing shell text from an arbitrary ISO path.
8. **Root advertises packages for default flake-utils systems, but the launcher/platform are Linux-oriented.** Verify which platforms are supported and constrain outputs rather than suggesting unsupported Darwin builds.
9. **Repository hygiene.** LICENSE, .env.example, and .editorconfig are empty. A compiled Python cache is tracked. Python cache patterns are missing at the repository root. The launcher README is still the Flutter template. Replace placeholders with project-specific setup, architecture, supported targets, and licensing information as appropriate.

## Verification performed

| Check | Result |
| --- | --- |
| Parse all eight tracked Python source files with Python AST | Passed |
| Parse JSON files, six ARBs, both Nix lockfiles | Passed |
| Parse three Cargo manifests and Cargo.lock as TOML | Passed; 154 locked Rust packages |
| Parse all 63 SVG files as XML | Passed; no script elements detected |
| Check all ARB message keys against English template | Passed; no missing keys |
| Compare package versions in pubspec.lock and pubspec.lock.json | Passed |
| Bash syntax check for tools/simulator/run.sh | Passed |
| Thumbnail extraction using local in-memory archives | Four checks passed: shallowest match, missing image, invalid PNG signature, oversized image |
| Existing backend unittest discovery | Could not run tests: imports fail because FastAPI is absent |
| Rust test/build, Flutter analyze/test/build, Nix evaluate/build | Not run: required tools absent from PATH |
| QEMU boot, Bluetooth, camera, remote mappings, A/B failure recovery | Not run; requires runtime/hardware setup |
| Dependency security advisory review, upstream API compatibility | Not performed; no claim that pinned versions are vulnerability-free |

There are four backend tests, four Rust network parser/polling tests, and two Flutter tests in source. No store daemon tests, pose lifecycle tests, pairing replacement tests, installer/update tests, or full integrated boot tests were found. Existing tests cover useful narrow cases but do not cover the highest-priority integration failures above.

## Suggested order of work

1. Resolve port allocation, production SSH credentials, and flake source boundaries; prove all deployment targets evaluate/build.
2. Make `/data` the persistent-state boundary and verify a slot switch preserves games, preferences, network credentials, and bonds.
3. Make install/update operations staged and transactional; add daemon concurrency and interrupted-write coverage.
4. Make first-boot setup controller-accessible and keep the remote gate effective throughout navigation.
5. Repair pose lifecycle/headless behavior and coordinate Bluetooth deadlines and replacement serialization.
6. Add reconnect/job recovery, complete validation/limits, then replace demo patient/care flows and finish localization.

The strongest existing foundations are separation of platform functions from widgets, parameterized SQLite queries, catalog offline fallbacks, streamed downloads, explicit launch-path containment, thumbnail size checks, and pinned Nix/Rust/Flutter dependency metadata. The main risks lie at component boundaries and state transitions, which narrow unit tests currently do not exercise.
