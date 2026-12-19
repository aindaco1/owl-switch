# Building OwlSwitch

OwlSwitch lives in the `owl-switch` repository and builds and installs as `OwlSwitch.app`. The signed DMG supplies only the hidden legacy aliases required by pre-1.6.4 updater contracts. This fork is macOS-only; CMake intentionally fails configuration on non-macOS hosts.

Run these commands from the repository root.

## macOS (ARM)

### Prerequisites (one-time)

**Set up Build tools:**

```bash
brew install cmake
```

**Install Qt 6.*:**

```bash
brew install qt
```

**Install runtime helpers for development and packaging:**

```bash
brew install mpv ffmpeg
```

OwlSwitch uses mpv as an external subprocess for video playback, `ffprobe` for local audio/subtitle track probing, and `ffmpeg` to merge high-quality Karaoke prefetches. Development runs can use Homebrew copies from `PATH`. Packaged apps embed all three helpers and their non-system dynamic libraries during `cmake --install`.

MoltenVK, installed as an mpv dependency, is also packaged with its license and
Vulkan driver manifest. It is discovered dynamically, so copying only `otool`
dependencies is insufficient. `HelperResolver` selects the enclosed manifest
through the child process's `VK_DRIVER_FILES`; installed apps do not depend on
Homebrew's driver search paths. Bundle validation requires this runtime, and
native release tests reject a fallback from `gpu-next`.

CMake also downloads pinned Apple Silicon-compatible Deno and the official universal yt-dlp onedir archive, verifies their SHA-256 checksums, and embeds them with their license files. The installed `helper-manifest.json` is the authority for versions, archive digests, paths, and the required onedir runtime. This avoids yt-dlp's first-use self-extraction while remaining independent of a user's Python, JavaScript runtime, yt-dlp, or Homebrew installation. Maintainers can test a local standalone helper with `-DYT_DLP_EXECUTABLE_OVERRIDE=/path/to/yt-dlp` or `-DDENO_EXECUTABLE_OVERRIDE=/path/to/deno`; release builds must use the pinned defaults.

Jellyfin playback sends authentication headers to mpv through a temporary owner-only mpv include file. Tokens are not placed in normal Jellyfin stream URLs, and the app's playback launch log redacts known token query parameters.

### Get the source

```bash
git clone <your-fork-url>
cd owl-switch
```

### Build

**First time, and after any CMakeLists.txt changes:**

```bash
cmake -B build -DCMAKE_PREFIX_PATH=/opt/homebrew/opt/qt . && cmake --build build
```

**For incremental builds:**

```bash
cmake --build build
```

### Run

The repository Run action and its terminal equivalent build first, stop any prior development instance, and open the app:

```bash
./script/build_and_run.sh
```

You can also double-click `build/OwlSwitch.app` in Finder, or run the executable directly:

```bash
APP_ROOT=$(pwd) ./build/OwlSwitch.app/Contents/MacOS/OwlSwitch
```

### Siri development preview

Set `PLATFORM` to a local Dust Wave Platform checkout with the Mac intent
tools. On Apple silicon with Xcode 27.3, run `./scripts/build-siri-preview.sh`.
This makes a separate, unsigned Debug bundle and checks the installed
metadata, weak imports and macOS 26 minimum. Use dependencies built for
Tahoe as described below. If a library requires a newer OS, replace it
with a verified compatible build and rerun the full bundle and helper
checks. Keep the original deployment target and the release checks intact.

“Replay the last ten seconds in OwlSwitch” uses a relative seek in the
active Local item without changing pause state. “Move the last karaoke song
up next in OwlSwitch” uses the persistent queue and the same player move
signal as a manual edit. It requires at least two upcoming songs, a matching
loaded entry, a synchronized queue and no transition or manual move in
progress. Check both the queue and actual playback order with disposable
media. Run `node --test siri/Queue.test.mjs` for the queue guards.

For live testing follow Platform's `tools/macos-development/README.md`.
Use Apple Development with a matching profile, preserving the helper
entitlements and the Sparkle signing order. Use a dedicated test account
with synthetic media. A separate bundle identifier alone does not isolate
the player's data. Verify repeated pause and resume on one loaded Local
item and a Local queue. Confirm actual playback state. A socket write only
means the controller accepted the request. A separate soundtrack, resume
prompt, missing session or another module must reject the request without
changing later playback. Standard builds omit both actions.

### Configuration

See [Config Storage](ARCHITECTURE.md#config-storage) for the data directory,
file inventory, and settings schema, and [installation and updates](INSTALL.md#update)
for legacy data migration.

### App icon

`assets/images/owl-switch.iconset/` is the canonical macOS icon source. Regenerate `assets/images/owl-switch.icns` with `iconutil -c icns assets/images/owl-switch.iconset`; the release uses that ICNS through `MACOSX_BUNDLE_ICON_FILE`, while the authoring iconset is excluded from installed app Resources.

## TLS release acceptance

Qt uses an embedded copy of the checksum-pinned CA bundle before any network
client is created; missing or invalid trust data stops startup. Do not merge
system-discovered roots back into that configuration. Plex API requests retain
certificate validation, and both mpv video and audio use verified TLS with the
bundled CA file. Servers with invalid chains now fail instead of receiving a
hostname-based exception.

Run `OWL_TLS_ACCEPTANCE=1 build/tls_trust_tests` for the opt-in Qt control and
twelve-chain acceptance. The default CTest suite stays offline.

Deno is pinned to 2.9.8. The current yt-dlp archive predates the eMudhra
revocations, so packaging installs a separately pinned certifi 2026.10.19 CA
file over its bundled CA file. The helper manifest records the CA version,
path and SHA-256; the verifier rejects altered bytes. mpv uses that same CA file.

Run the final app's `Contents/Resources/bin/deno` with
`run --allow-net scripts/check-deno-tls.mjs` before release. All 12 disclosed
chains must fail with certificate errors, while the normal HTTPS control
succeeds. Validate the installed CA file separately with Python/OpenSSL and
exercise yt-dlp/mpv with that same file. These opt-in network checks do not
count DNS failures or timeouts as evidence of protection. Qt and Sparkle also
depend on system trust and must be checked on the target Mac.

## Debugging & logs

OwlSwitch logs to **stdout/stderr** via Qt's `qDebug` / `qWarning` and writes already-sanitized, owner-only rotating structured events under `diagnostics/` in the existing Application Support directory. Settings → Diagnostics previews the bounded events and provides explicit Send Report/Clear Local Log actions; reports are never sent automatically.

The GitHub-issue aggregation Worker lives in `diagnostics-relay/`. `npm run check` tests and dry-runs it without deployment. Its [deployment guide](../diagnostics-relay/README.md) documents the dedicated KV bindings, GitHub App secrets, configuration health check, and explicit synthetic delivery test. Relay deployment is independent of desktop app releases; a healthy configuration alone does not establish GitHub delivery.

### Running from source

Just run the binary in a terminal and the logs will print right there:

```bash
APP_ROOT=$(pwd) ./build/OwlSwitch.app/Contents/MacOS/OwlSwitch
```

### mpv playback logs

During playback the app hands off to mpv as a subprocess (see [ARCHITECTURE.md → Playback Hand-off](ARCHITECTURE.md#playback-hand-off-mpvcontroller)). `MpvController` writes mpv's own output to a log file in the temp dir alongside its IPC socket (`/tmp/owl-switch-mpv.sock`) — useful when a video will not play.

The app also writes a session marker to the same log. Known sensitive URL query keys such as `api_key`, `access_token`, `token`, and `X-Plex-Token` are redacted before that marker is written.

### Qt / QML debugging knobs

These environment variables help when the UI itself is misbehaving:

```bash
QT_LOGGING_RULES="qt.qml.*=true"   # verbose QML engine logging
QML_IMPORT_TRACE=1                 # trace QML import resolution (missing modules/components)
```

Set them inline, e.g. `QML_IMPORT_TRACE=1 APP_ROOT=$(pwd) ./build/OwlSwitch.app/Contents/MacOS/OwlSwitch`.

## GitHub Actions

### Release credentials

The release workflow uses encrypted repository Actions secrets and App Store Connect API-key notarization. Configure these names without committing their values:

- `APPLE_CERT_P12_BASE64`: base64-encoded Developer ID Application certificate archive.
- `APPLE_CERT_PASSWORD`: password for that certificate archive.
- `APPLE_API_KEY_P8_BASE64`: base64-encoded App Store Connect API private key.
- `APPLE_API_KEY_ID`: App Store Connect API key ID.
- `APPLE_API_ISSUER_ID`: App Store Connect API issuer ID.

The workflow writes credentials only under the ephemeral runner temp directory, restricts the API key permissions, and deletes both the temporary keychain and credential files in an `always()` cleanup step. GitHub Actions are pinned to reviewed commit SHAs.

### How to trigger a build

Pushing a new version tag triggers the release workflow. After updating the
version declarations and dated changelog entry, tag the verified commit with the
full `APP_RELEASE_TAG` value from `CMakeLists.txt` and push that tag. Choose a new
release version; never retag an existing release. Pre-release tags exercise the
same distribution workflow and are published as GitHub pre-releases.

Before pushing the tag, wait for the exact commit's `main` CI run to succeed.
That run assembles, verifies, provenance-attests, and retains the unsigned
release app for seven days. The release refuses a different commit, a failed or
non-`main` run, a self-hosted provenance claim, modified packaging scripts, an
unsafe archive, or altered bundle contents instead of silently rebuilding.

Tags containing `-rc`, `-beta`, or `-alpha` are published as GitHub pre-releases.
The numeric portion of the tag must match the `project(...)` version in `CMakeLists.txt`, and the full tag must match `APP_RELEASE_TAG`; CI rejects either mismatch before building. Public release notes are generated from the full tag's section in [CHANGELOG.md](CHANGELOG.md), so bump both declarations and finalize the matching dated changelog entry before tagging.

If a tag push does not produce an Actions run, use **Actions → Release → Run workflow** and enter the existing tag. The manual path checks out that tag, requires its retained exact-commit CI app, and runs the same version validation, signing, notarization, and publication steps; it does not build arbitrary untagged source or bypass CI evidence.

### What the workflow does

The intended workflow is a macOS Apple Silicon build:

| Job | Runner | Output |
|---|---|---|
| `build-macos-arm64` | `xcode-27` (arm64) | Notarized app artifact |
| `package-macos-arm64` | `xcode-27` (arm64) | `owl-switch-<tag>-macOS-arm64.dmg` |

CI and both release jobs use the newest stable Xcode 27 installed on
GitHub's `xcode-27` image. [The toolchain selector](../scripts/macos_ci_toolchain.py)
uses numeric version order, excludes pre-release builds and sets
`DEVELOPER_DIR` for that job. The artifact records the exact compiler version.
Restore requires the same version and a GitHub-hosted macOS 27 build. If the
image changes between jobs, rerun CI for the exact commit before retrying
the release.

The supported minimum is macOS 26.0 on Apple Silicon. CI passes that target
to CMake, which also writes it to `LSMinimumSystemVersion`. The Homebrew step
uses `HOMEBREW_FAKE_MACOS` only to select Tahoe bottles from the pinned formula
snapshot (`2086a7fd79c2936dbee4a0c8bfc8484220d0a1ae`, October 19, 2026).
It refreshes preinstalled runtime dependencies on the disposable runner.
Setting the CMake target alone leaves newer prebuilt libraries unchanged.
The bundle check rejects missing arm64 version records and any helper,
framework or library requiring a newer system. Local development can still
use the installed host libraries. For a distribution check, set
`OWL_MACOS_TARGET=26.0` when running `scripts/macos_verify_bundle.zsh`.

The exact-commit `main` job builds and tests for arm64, embeds the helpers,
runs `macdeployqt` without its temporary ad-hoc signing, prunes unused QML
plugins, and verifies the bundle. CI ad-hoc signs the prepared app and runs the
native display regression suite. It records a complete file, mode,
hash, and contained-symlink manifest, packages the app as a seven-day internal
artifact, and issues GitHub-hosted build provenance for that exact source
commit. The release downloads only that artifact from the exact successful
`main` CI run, verifies its provenance, metadata, packaging-contract hash,
bundle manifest, app identity/version/architecture, helper versions, and every
Mach-O dependency before signing. It then performs the same stripped-runtime
checks (including one live extraction from each Karaoke source, one Local
playlist expansion canary, and one actual Local YouTube audio-stream attempt),
Developer-ID signs, runs the native display suite against that signed app,
then notarizes and staples it. Compilation and deployment are not repeated after
tagging; native regression, signing, and distribution trust checks remain fresh.

The formula pin preserves mpv `0.41.0_10` with libplacebo `7.360.1`. The live
`0.41.0_12`/`7.387.0` pair crashed before the first decoded frame on both CI
platforms during 1.7.3 preparation. Update this snapshot deliberately and require
the complete native display gate before accepting a new media dependency set.

The notarized app crosses jobs only as a `ditto` ZIP so signatures,
entitlements, and the stapled ticket survive intact. A fresh macOS 27 job
verifies that sealed app, stages exactly the app plus an `/Applications`
shortcut, validates that layout with `scripts/macos_dmg_contract.zsh`, downloads
checksum-pinned `rcodesign` 0.29.0, creates and Developer-ID signs the DMG,
verifies the embedded signing certificate's team against the app, validates the
image checksum, notarizes and staples it, mounts it read-only to recheck the
shared layout and app contract, validates Gatekeeper acceptance, and publishes
the DMG plus its SHA-256 checksum.

The release also supplies `OwlSwitch.zip` and a signed `appcast.xml` for the shared Sparkle adapter. The same notarized app goes into both ZIP and legacy DMG. `scripts/package_sparkle.sh` pins Sparkle tools by checksum; the private signing key remains in the repository release secret. Corresponding source includes the pinned Platform submodule. See [shared support migration](SHARED_SUPPORT_MIGRATION.md).

Qt frameworks and plug-ins are signed explicitly before the app, while Sparkle
helpers retain their reviewed entitlements. `scripts/verify_macos_signatures.sh`
checks every bundled Mach-O file for the expected Developer ID team and secure
timestamp before notarization. Strict signature verification alone also accepts
ad hoc signatures and is not sufficient for distribution. The unpublished
1.7.0 candidate exposed this distinction; its tag is retained, and 1.7.1 includes
the corrected signing and regression check.

### DMG signing/notarization recovery runbook

The normal release workflow is canonical. Use this recovery only when the app job has completed and produced `notarized-app-arm64`, but the packaging job fails while signing the outer DMG on a hosted runner.

This failure occurred during the 1.1 and 1.2 release investigations: Apple's `codesign` signed and notarized the app successfully, then returned either `No such process` or `host has no guest with the requested attributes` while signing an otherwise valid DMG on hosted macOS runners. The failure reproduced on clean macOS 15 and macOS 26 arm64 runners, and `codesign` returned the same guest/host error when asked only to display a DMG that `rcodesign` had successfully signed. The normal workflow therefore uses the checksum-pinned open-source `rcodesign` implementation only for the outer DMG and its pre-submission signature report. That report must show a valid cryptographic signature, an Apple-rooted Developer ID Application certificate for the same team as the app, and an Apple timestamp. Apple's notarization service then validates the submitted DMG, Apple's tools staple and validate the ticket, and Gatekeeper must accept the final image. The earlier 1.0 DMGs had actually been packaged locally; the `1.0` tag did not match the old workflow's `v*.*` trigger.

Keep these failure modes separate:

- The pinned signer's signature report or `hdiutil verify` fails: the DMG is invalid; rebuild it. Do not submit or publish it.
- `rcodesign` cannot produce a valid, timestamped Developer ID signature with the expected certificate team, or Apple rejects that signature during notarization: recover by signing the DMG on a trusted maintainer Mac.
- `notarytool submit` prints a submission ID but never prints `Successfully uploaded file`, or exits with signal 10/138: the upload did not finish. An indefinitely `In Progress` record is not evidence that Apple is still scanning it.
- `notarytool` reports `Network.NWError error 54` / `Connection reset by peer`: retry from GitHub Actions rather than repeatedly creating incomplete local submissions.
- `gh release upload` reports `tls: bad record MAC`: retry the upload over HTTP/1.1 with `GODEBUG=http2client=0 gh release upload ...`.

The recovery path deliberately separates the two operations at the failure boundary:

1. Download the exact `notarized-app-arm64` artifact from the failed release run.
2. On a trusted maintainer Mac, extract it with `ditto`, validate the app with `codesign --verify --deep --strict` and `xcrun stapler validate`, stage the app plus an exact `Applications -> /Applications` shortcut, validate that staging directory with `scripts/macos_dmg_contract.zsh validate-layout`, create a UDZO DMG with `hdiutil create`, and Developer-ID sign the DMG with a secure timestamp.
3. Validate the candidate before it leaves the Mac:

   ```bash
   hdiutil verify owl-switch-v1.7.1-macOS-arm64.dmg
   codesign --verify --verbose=4 owl-switch-v1.7.1-macOS-arm64.dmg
   codesign -dvvv owl-switch-v1.7.1-macOS-arm64.dmg
   ```

   Confirm the output shows the expected Developer ID signing certificate, a
   `Timestamp=...` line, and no verification error. The checksum-pinned
   `rcodesign` path can leave the DMG CodeDirectory's `TeamIdentifier` unset;
   this is distinct from the signing certificate's team. Use
   `scripts/macos_dmg_contract.zsh verify-signed <absolute-dmg-path> <version> <team> <bundle-id>`
   to cryptographically require the certificate's team, Apple trust anchor and
   Developer ID Application profile, then validate the mounted app. Do not infer
   trusted identity from a displayed authority string alone.

4. Upload only that signed, verified DMG to a **draft** GitHub release for the existing tag. Never publish the unstapled recovery asset.
5. Run **Actions → Recover DMG Notarization → Run workflow**, entering that tag. The recovery workflow refuses a non-draft release or a mismatched tag/version. It downloads the exact draft asset, verifies the DMG and enclosed app (signature, stapled app ticket, team, bundle ID, version, and arm64 architecture), submits the DMG from GitHub's macOS runner, staples and validates it, replaces the draft asset, creates its SHA-256 file, and only then publishes the release.
6. Download the published DMG and checksum into a clean directory and repeat `shasum -a 256 -c`, `hdiutil verify`, `codesign --verify`, `xcrun stapler validate`, and the enclosed-app checks. This last download tests what users and the in-app updater will actually receive.

Do not weaken or skip signing/notarization checks to make a release green. Keep the draft private until the recovery workflow has replaced the asset with the stapled DMG and all validations pass.

## Local Verification

Recommended checks before committing code changes:

```bash
git submodule update --init shared/dust-wave-platform
node scripts/test.mjs
qmllint -I views Main.qml views/*.qml views/Components/*.qml modules/jellyfin/views/*.qml modules/karaoke/views/*.qml modules/retro_tv/views/*.qml modules/local_files/views/*.qml modules/tumblr_screensaver/views/*.qml modules/nature/views/*.qml
git diff --check
```

The standard development command requires Node.js 20.9+ (`brew install node`).
It builds, runs CTest and evaluator unit tests, captures five synthetic recovery
messages, and runs live Jev meaning checks by default. See
[Jev setup and interpretation](JEV_EVALUATION.md) for credentials, bounded costs,
and evidence. Use `node scripts/test.mjs --offline` to explicitly run local checks
and prepare requests without authentication or Jev calls. Offline success is not
a combined Jev pass. CI uses this explicit offline mode so pull requests require
no cloud credentials; native display and packaging gates still run separately.

Focused `cmake --build build` and `ctest --test-dir build --output-on-failure`
remain available and make no Jev calls. The standard runner disables the optional
live-service canaries below; run them separately when applicable.

The Karaoke backend suite skips its network integration case by default. Run it explicitly when changing the channel extractor or pinned helpers:

```bash
KARAOKE_LIVE_TEST=1 ./build/karaoke_backend_tests refreshesLiveCatalog
KARAOKE_LIVE_TEST=1 ./build/karaoke_backend_tests prefetchesLivePlaybackMedia
```

Local's backend suite skips its public YouTube playlist canary by default. Run it when changing playlist validation, expansion, or the pinned helpers:

```bash
LOCAL_FILES_LIVE_TEST=1 ./build/local_files_backend_tests importsLiveYouTubePlaylist
```

Nature's backend suite also skips its real-service canary by default. Run it when changing the request, license, or response policy:

```bash
NATURE_LIVE_TEST=1 ./build/nature_backend_tests fetchesLiveObservations
```

Nature sound has a separate catalog canary and a real-mpv decoder check. The
latter exercises three generated recordings with null audio output; it verifies
rotation and overlaps but does not replace physical listening:

```bash
NATURE_AUDIO_LIVE_TEST=1 ./build/naturesoundtrack_tests liveCatalog
NATURE_AUDIO_REAL_MPV=/absolute/path/to/mpv ./build/audiocrossfadeplayer_tests realDecoderRotatesToNaturalEnd
```

For video-window changes, follow the [native display regression guide](../tests/native_display/README.md)
on an idle Mac. It owns the virtual-display commands, prerequisites, and evidence
contract. CI runs the suite on the prepared app, and the release workflow runs it
on the Developer ID signed app before publication. Missing prerequisites fail
the gate. Virtual displays do not replace physical-monitor wake/cable checks.

For manual media checks, use the [contribution checklist](CONTRIBUTING.md#testing).

For packaging changes, also run a local install into a temporary prefix and confirm bundled helpers launch:

```bash
cmake --install build --prefix /tmp/owl-switch-install-test
/tmp/owl-switch-install-test/OwlSwitch.app/Contents/Resources/bin/mpv --version
/tmp/owl-switch-install-test/OwlSwitch.app/Contents/Resources/bin/ffmpeg -version
/tmp/owl-switch-install-test/OwlSwitch.app/Contents/Resources/bin/ffprobe -version
/tmp/owl-switch-install-test/OwlSwitch.app/Contents/Resources/bin/yt-dlp --version
/tmp/owl-switch-install-test/OwlSwitch.app/Contents/Resources/bin/deno --version
```

Also verify the installed helpers with a stripped `PATH` so development-only
dependencies cannot satisfy the packaging check.

Run the DMG layout fixtures independently when changing packaging or release workflows:

```bash
/bin/zsh tests/MacosDmgContractTest.zsh "$PWD/scripts/macos_dmg_contract.zsh"
```

These fixtures validate staging and layout policy only. A local unsigned image is not evidence that the release is Developer-ID signed or notarized; use a release-candidate tag to exercise the complete distribution workflow.

After running `macdeployqt`, use `scripts/macos_prune_qt_deployment.zsh` to retain only QML plugins found by `qmlimportscanner`, then run `scripts/macos_verify_bundle.zsh` before signing. The release workflow is the canonical invocation for both scripts.

### Cleaning Generated Artifacts

Keep one current `build/` tree for incremental development and tests, including
its pinned `bundled-helpers/` runtime and the small `jev/` evidence records. Keep
the shared submodule, diagnostics-relay dependencies, test fixtures, and local
development configuration. In particular, `.owl-switch-development.json`,
`.env*`, `.dev.vars`, and local auth/state are not disposable build output.

Preview only obsolete packaging output (and individually identified alternate
build trees), then remove the reviewed paths:

```bash
git clean -ndX -- dist install
# Only after checking that neither path contains evidence you need:
git clean -fdX -- dist install
```

Do not run blanket `git clean -fdX`: it also deletes ignored local configuration
and dependencies. Move unfamiliar generated files or duplicate cloud-sync
copies to Trash for recovery; verify source copies against their canonical
tracked file before removing them. Preserve active worktrees and delete only
branches already merged (or whose squashed PR is verified merged).

If the current build genuinely needs resetting, preserve needed Jev evidence,
then clean CMake's generated targets and rebuild using the retained helper cache:

```bash
cmake --build build --target clean
cmake -B build -DCMAKE_PREFIX_PATH=/opt/homebrew/opt/qt .
node scripts/test.mjs --offline
```

Testing-only Jev changes deploy by merging reviewed code and documentation to
`main`. They do not require a version bump, release tag, app installation, relay
deployment, or published DMG. CI's unsigned app is a verification artifact, not
a new release.

When applying hardened-runtime signatures, sign Deno with
`packaging/deno.entitlements` so V8 can allocate JIT memory. The signed-runtime
helper check executes JavaScript; `--version` alone does not exercise V8.
Sign the yt-dlp onedir launcher with
`packaging/yt-dlp.entitlements` because it loads its adjacent Python runtime
dynamically, and sign every nested Mach-O runtime file before the launcher. Sign mpv with
`packaging/mpv.entitlements` because its LuaJIT engine generates executable
memory when loading playback scripts.

### Output

**While the workflow is running:**

Go to **Actions** → select the workflow run → each build job has an **Artifacts** section at the bottom where you can download that job's output before the release is published.

**After the workflow completes:**

Go to the repository on GitHub → **Releases** → select the release for the tag you set. The DMG is listed under Assets.
