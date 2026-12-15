# What to bring over from 240-MP after OwlSwitch 1.8.0

**Implemented for 1.8.1 on December 15, 2026.** This record preserves the
baseline failures and acceptance criteria. See the [architecture guide](../ARCHITECTURE.md)
for current behavior. The three changes preserve the six visible modules,
defaults, storage formats and mpv interface.

The [1.6.5 review](upstream-sync-1.6.5.md) ended at `fbbcd3c`.
The [full upstream comparison](https://github.com/anthonycaccese/240-MP/compare/fbbcd3c1fecfc56967f43999495c722553d19a5a...39f39a1062eb9497675c21bb40508a6cc8cd66cf)
covers 12 commits and 33 files. [OwlSwitch 1.8.0](https://github.com/aindaco1/owl-switch/pull/45)
(`41eaa70`) already shipped watched labels and Local queue cursor restoration.
Only [three upstream commits](https://github.com/anthonycaccese/240-MP/compare/6370c4a3dfd4f60d1d9d9ecce2b55222d79814be...39f39a1062eb9497675c21bb40508a6cc8cd66cf)
postdate that release. Use `39f39a1` as the next review baseline.

## Decisions and acceptance criteria

### 1. Protect Local resume history when the next file fails

[Upstream YouTube shuffle](https://github.com/anthonycaccese/240-MP/commit/122c00f2c8ce338d5f271aa4601f19caed2cec95)
guards against mpv returning timing from the previous file. On 1.8.0, both Local players
used those values. In the failure cases, a three-second video A ended, then an
unreadable video B failed before loading. B had a saved position of 17 seconds.

| Playback route | Result after reloading history from disk |
|---|---|
| Saved queue, three runs | All three erased B's position. Two marked B failed. One received no final item error and left B queued. |
| Direct M3U8, one run | The playlist pointed to B with A's time of 2,966 ms, overwriting 17,000 ms. |
| Saved queue control, playable B stopped after one second | B retained 17,000 ms as expected. |

1. Extend [the Local queue fixture](../../tests/qml/tst_local_queue_return.qml)
   to observe history writes. Send A's end-of-file event, a move to B, then
   process failure before B reports any timing. Test both with and without B's item
   error event. Add the direct playlist case and assert saved time and index.
2. Fix the shared cause once in [MpvController](../../src/player/MpvController.cpp).
   Its IPC handler ignored unavailable time and duration, so process exit could
   report A's last samples for B. Invalidate both on mpv's `start-file` event
   and retain valid samples through shutdown of the same file. A playlist index
   change alone can also follow a queue edit. Add [controller tests](../../tests/MpvControllerTest.cpp)
   for a new file with no samples and ordinary shutdown with valid samples.
3. Keep history policy in Local. [Play Now](../../modules/local_files/views/Player.qml)
   saved even a bare playlist index on 1.8.0. Preserve the previous bookmark
   when the next file never plays. [QueuePlayer](../../modules/local_files/views/QueuePlayer.qml)
   should preserve the 95% completion rule and short-file EOF recovery, and
   mark a known failed entry once even if the item error was missed. Keep UUID
   selection separate from path-based history.

**Done when** the queue clears only A's bookmark, B keeps its saved time and
shows failure, and Back selects A. Direct M3U8 preserves the original time
and index. Stopping seven seconds into a playable one-minute B saves B's
own time. Cover duplicate paths, shuffle, repeat and an
initial file loaded before the first playlist position. Recheck with real mpv
and temporary media and data directories.

### 2. Skip each Jellyfin segment once and reset the button on relaunch

[Upstream Plex skipping](https://github.com/anthonycaccese/240-MP/commit/3ee0f404371a7ab9962f900e0563067cc42a9af5)
tracks individual markers. [Jellyfin's player](../../modules/jellyfin/views/Player.qml)
used one flag per type on 1.8.0. Offscreen tests skipped only the first of two credit
segments, left a Skip button active on moving directly into an Off segment,
and failed to show it again after a simulated transcode retry.

1. Add these cases under `tests/qml/`. Replace the two flags with one set of
   automatically skipped segments keyed by type, start and end within the item.
   Keep that set across retries and track switches. Clear it on item change.
2. Let one position handler decide whether to seek, show or clear the button.
   Reset active segment and prompt state when mpv exits. Ignore late replies
   for another item and button presses without an active Button segment.
   Reuse `fetchSegments`, the independent Intro and Credit settings and the
   existing mpv overlay.

**Done when** both segments skip once, rewind plays them, retry restores the
button, Off stays silent and the next episode starts fresh. Verify a direct
stream, a transcode switch, and one stop report per playback session.

### 3. Return to the episode that autoplay reached

The [upstream autoplay change](https://github.com/anthonycaccese/240-MP/commit/1b62dde62afb3394f0e7c142931df30f6134b9d9)
updates the return cursor. In OwlSwitch, playing A then autoplaying B returned
to B's details but highlighted A on the next Back.

1. Extend [the Jellyfin playback tests](../../tests/qml/tst_jellyfin_playback.qml)
   with that route. Use [Root.qml](../../modules/jellyfin/views/Root.qml)'s
   existing `updateBackItem` path to carry B's ID to the originating episode list.
2. Resolve the ID in [Items.qml](../../modules/jellyfin/views/Items.qml) as
   filtered pages arrive. Retain the current index fallback when B is absent,
   filtered out or in another season. Cancel pending restoration on user input.

**Done when** Back selects B even after a delayed page or watch-history refresh.
Keep the user's filter and the existing navigation stack. Make no extra requests.

## What to leave out

| Upstream change | Decision for OwlSwitch |
|---|---|
| Jellyfin `39f39a1` and Plex `6370c4a` watched indicators | Keep [the existing labels](../../modules/jellyfin/views/JellyfinMedia.js) and server-driven refresh. Dimming duplicates the labels. Skip fetching season totals until a view needs them. Manual watched controls remain on the [roadmap](../ROADMAP.md). |
| Dynamic settings in `3ee0f40` | The only capability-gated [settings](../../modules/jellyfin/manifest.json) use static options. Revisit the loader when a gated dynamic option exists. |
| YouTube playlist UI in `122c00f` and `1b62dde` | Local already shuffles snapshots and restores by UUID. Keep soundtrack imports audio-only and preserve Karaoke's editable order. |
| Plex Play All and shuffle in `e2b4a47` and `02bc631` | Defer. Jellyfin already autoplays in aired order. A second advance path could compete with it, and the Plex episode shuffle suppresses history. If requested, start with a finite list of loaded episode IDs and reuse the existing player and session reporting. |
| Choice overlay in `02bc631` | When touching the three Local and Jellyfin resume prompts together, extract their keyboard selection and rendering into one component with stable action IDs. Keep playback policy in each caller and destructive confirmations separate. |
| Plex folder browser `a82971c` | Jellyfin already traverses server folders and collections. A separate on-disk view for every library needs a demonstrated use case. |
| NFC `38f507d`, install notes `3985ac6`, Pi decoding `292580e`, service reboot `e3cfb90` | Outside the current Apple Silicon app and deployment model. |

## Verification

Eight QML cases and the controller case for a new file without samples
failed on 1.8.0. All passed on the fix, including the transcode audio
switch and the watch history refresh. Jellyfin tests drive the real QML
views with simulated backend and mpv signals. A live server was not used.

The Local checks used the actual QML players, C++ backend and controller,
mpv 0.41.0 with null output, and temporary media and data directories.
After reloading from disk, B retained its 17,000 ms bookmark and was
marked failed in all three saved queue runs. Direct M3U8 playback retained
the bookmark and index 1. The playable control kept its original bookmark.

For future changes, run `media_navigation_qml`, `local_files_backend`,
`mpv_controller`, `jellyfin_backend` and `jellyfin_media`, then follow
[local verification](../BUILDING.md#local-verification) and the applicable
[manual checks](../CONTRIBUTING.md#testing). For shared timing changes,
also check Karaoke transitions, Retro replacement and Nature audio isolation.
