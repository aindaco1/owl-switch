# Native video display regressions

These tests run the actual OwlSwitch app and its mpv subprocess on real macOS
virtual monitors. The private CoreGraphics display helper is test-only and is
never installed in the application. No display driver or third-party app is needed.

Run serially on an idle, logged-in macOS desktop. The suite activates its own app
windows; concurrent human input or other GUI tests can invalidate focus checks.
Use the existing release bundle, or the development app after building:

```sh
python3 tests/native_display/regression.py --app build/OwlSwitch.app \
  --evidence dist/native-display-regression.json
```

The default suite checks ten fresh app launches, the first visible video window,
settled bounds on all four edges, absence of accessible title-bar controls,
controller focus, pause/resume/seek/stop through actual keyboard input, the next
queued video, a deliberately delayed startup with another test app focused,
cancelled startup, same-screen playback, 1×/2× scaling, letterboxing on a non-16:9 display, and
left/above placement.
It seeds the existing Local saved queue with two generated clips under an isolated
`DATA_ROOT`; `TMPDIR` and mpv configuration are isolated too. Each cold start
focuses the controller and uses Tab/Return to start the queue, matching a user
opening video rather than racing background saved-queue autoplay. It does not use a
product test mode or alter the installed app's settings.

The native trace polls WindowServer during window creation. It waits up to 20
seconds for the first visible window, then records three seconds of opening
behavior. The delayed-start case holds mpv for 3.5 seconds before window creation
to verify that a cold launch cannot outlast the observation window. It rejects a small
video-sized initial window while allowing macOS's brief window-opening animation;
settled frames must match the selected screen within one logical point. The
chrome oracle requires a real accessible video window and no close/minimize/zoom
controls. A deliberately decorated, windowed negative control must fail both the
geometry and chrome assertions. A true mpv fullscreen property alone cannot pass.

Decoder readiness can precede WindowServer visibility. Snapshots allow eight
seconds for native window and Accessibility data to become readable, recording
failed observations and AX error codes. They never wait for the desired bounds,
chrome, or focus before asserting those values. Unreadable frame/button attributes
fail explicitly; an AX error cannot count as an absent title bar. The negative
control also waits for its native window transition rather than an IPC property
acknowledgment. CTest exercises these observation rules with deterministic delayed,
unreadable, undersized, decorated, and incorrectly focused fixtures.

Packaged-app cases start with an invalid inherited Vulkan driver path. The app
must replace it with its bundled MoltenVK manifest and report `gpu-next` as the
active video output. This prevents a developer's Homebrew installation from
masking a missing driver and a software-rendering fallback on clean Macs.

Requirements: macOS with WindowServer, Xcode command-line tools, Python 3,
`pkg-config`, Qt 6, and existing Accessibility inspection/event-posting permission
for the test runner. The bundled ffmpeg generates the clip; development builds can
use ffmpeg on PATH. Permission checks do not prompt or modify system permissions.
Missing prerequisites fail explicitly. Screen Recording is reported but is not
required: this suite uses WindowServer geometry and Accessibility, not screenshots.

A quick capability check (no video assertions) is also available:

```sh
python3 tests/native_display/smoke.py --require-window-access \
  --evidence dist/native-display-capability.json
```

Both scripts share the same display fixture and desktop lock. Each display helper
has a ten-minute lifetime bound. Normal exit, assertion failure, and interruption
close only test-owned processes and restore the original display geometry/scale.
JSON evidence contains test-owned window/focus/display state, app version, OS,
and executable hash. Reduced
`--cold-starts` or `--basic-only` runs are diagnostics, not full release acceptance.

The virtual display API follows [Chromium's own macOS display tests](https://chromium.googlesource.com/chromium/src/+/HEAD/ui/display/mac/test/virtual_display_util_mac.mm).
It is runtime-checked because it is private. Local fixture capability passed on
macOS 26.6.2, Apple Silicon, Qt 6.11.1. Hosted-runner availability must be verified
separately; a passing offscreen test or fixture smoke is not a native video pass.

CI and the signed release workflow run the full suite as required gates. The
hosted `Apple Virtual` primary resizes automatically when a monitor is added;
the fixture permits only that hosted controller dimension change and verifies
exact restoration after removal. Local physical displays must stay unchanged.
Prepared unsigned bundles need ad-hoc signatures on mpv/ffmpeg/ffprobe and the
app before execution; CI does this explicitly. The regression driver never
changes a supplied app signature, so it also accepts the signed release bundle.
Physical cable/firmware/wake behavior is outside this simulated display coverage.

### Explicit test focus switches

The probe requests `AXFrontmost` only in its explicit `activate` command and reports any accessibility error. Ordinary snapshots, startup tracing, and key delivery keep the probe prohibited from activation. This models the test's deliberate user switch while preserving the assertions that playback must not steal focus. Snapshots retain the frontmost bundle identifier to distinguish an app regression from a hosted-desktop interruption.

The independent sentinel completes AppKit launch and processes native events, so AX activation requests are serviced before focus assertions. macOS 27 acceptance exercises the accessory video-helper policy for both same-screen and separate-screen playback.

### Published signed app on macOS 26 and 27

After publication, dispatch **Verify distributed macOS app** with the release tag.
Use `xcode-27` for the current system and `macos-26` for the minimum supported
system. It checks out that tag's test contract, downloads the public DMG, verifies its
checksum, notarization, developer identity, version and layout, then runs the full
native suite against the mounted signed app. It neither rebuilds nor re-signs the
app. The retained evidence identifies the public assets and tested executable hash.
Keep physical monitor and wake checks and prior-version updater testing separate.

### Shared fixture migration (local review)

The generic display/window helpers now come from Platform's separately licensed
GPL-3.0 `tools/macos-display` 0.1.0 at
`6bb9854149203ee71445bf150c4ba86fac607d04`. OwlSwitch retains its Qt enumerator,
launch/settings/media setup and all video assertions. The adapter shares the
original desktop lock, including compatibility with older suites.

Validation on this desktop: all five deterministic native regression tests passed;
the migrated Qt fixture passed 1×/2× capability and exact restoration checks.
The final migrated full-app run passed all 18 cases against the existing app,
including ten cold starts and every display layout, with exact restoration.
Earlier desktop focus interruptions were retained as diagnostic evidence; one
was Record taking the foreground. No assertions were weakened for the passing run.
This validates the local migration, not a new published release or physical hardware.
The migration is kept in the isolated `paper/shared-display-fixtures` branch.

Rollback: revert this migration commit and restore its parent gitlink; the original
local support.py and two native probes then return together. No installed app or
user settings were changed by this source migration.
