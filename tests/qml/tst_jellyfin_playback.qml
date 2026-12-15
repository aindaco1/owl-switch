import QtQuick
import QtTest
import "../../modules/jellyfin/views" as Jellyfin

Item {
    id: root
    width: 640
    height: 480
    property real sw: width
    property real sh: height
    property color surfaceColor: "black"
    property color primaryColor: "white"
    property color secondaryColor: "yellow"
    property color tertiaryColor: "gray"
    property color accentColor: "cyan"
    property string globalFont: "Monaco"
    property bool hasMediaOutputScreen: false

    QtObject {
        id: moduleRoot
        property string moduleId: "com.owlswitch.jellyfin"
    }
    QtObject {
        id: appCore
        function get_module_info(mid) { return {name: "Jellyfin"} }
        function get_setting(mid, key) {
            return {intro_skip: "Button", outro_skip: "Auto",
                    autoplay_next_episode: true, resume_playback: "no"}[key]
        }
    }
    QtObject {
        id: jellyfinBackend
        readonly property var first: ({id: "A", type: "episode", title: "First", summary: ""})
        readonly property var next: ({id: "B", type: "episode", title: "Second", summary: ""})
        property var rows: [first, next]
        property bool more: false
        property var stops: []
        signal streamUrlReady(string url, var headers)
        signal nextEpisodeReady(var next)
        signal segmentsReady(string itemId, var segments)
        signal errorOccurred(string message)
        signal itemLoaded(var detail)
        signal itemsPageLoaded(var rows, bool reset, bool finished)
        signal librariesLoaded(var items)
        signal logoutComplete()
        signal watchHistoryChanged()
        function get_auth_state() { return "authed" }
        function get_active_server_name() { return "fixture" }
        function get_active_user_name() { return "" }
        function get_last_audio_language() { return "" }
        function get_last_subtitle_language() { return "__off__" }
        function set_last_track_languages(audio, subtitle) {}
        function load_libraries() { librariesLoaded([]) }
        function load_items_for_type(parentId, itemType, recursive) { itemsPageLoaded(rows, true, !more) }
        function load_item_detail(id) { itemLoaded(id === first.id ? first : next) }
        function request_playback(id, source, audio, subtitle, transcode, ticks) {}
        function load_next_episode(id) { nextEpisodeReady(next) }
        function report_playback_stopped(id, source, ticks, failed) { stops = stops.concat(id) }
        function fetchSegments(id) {}
    }
    QtObject {
        id: mpvController
        property var seeks: []
        property bool prompt: false
        signal durationChanged(int ms)
        signal positionChanged(int ms)
        function seekTo(ms) { seeks = seeks.concat(ms) }
        function showOsdSkipPrompt() { prompt = true }
        function clearOsdPrompt() { prompt = false }
        function loadAndPlayWithOptions(url, options) { prompt = false }
        signal skipRequested()
        signal subtitleCycleRequested()
        signal audioCycleRequested()
        signal playbackEnded(int position, int duration, string reason)
    }
    Component {
        id: player
        Jellyfin.Player { navParams: ({detail: jellyfinBackend.first}) }
    }
    Component { id: router; Jellyfin.Root { anchors.fill: parent } }

    TestCase {
        name: "JellyfinPlayback"
        when: windowShown
        readonly property var intro: ({type: "Intro", startMs: 100, endMs: 200})
        readonly property var outro: ({type: "Outro", startMs: 200, endMs: 300})

        function init() {
            mpvController.seeks = []
            mpvController.prompt = false
            jellyfinBackend.stops = []
            jellyfinBackend.rows = [jellyfinBackend.first, jellyfinBackend.next]
            jellyfinBackend.more = false
        }

        function test_distinctSegmentsRewindRetryAndNextEpisode() {
            var view = createTemporaryObject(player, root)
            verify(view)
            var credits = {type: "Outro", startMs: 500, endMs: 600}
            jellyfinBackend.streamUrlReady("https://example.invalid/videos/direct", [])
            jellyfinBackend.segmentsReady("A", [outro, credits])
            mpvController.positionChanged(225)
            mpvController.positionChanged(350)
            mpvController.positionChanged(230)
            mpvController.positionChanged(510)
            compare(mpvController.seeks, [300, 600])
            mpvController.playbackEnded(510, 1000, "failed")
            jellyfinBackend.streamUrlReady("https://example.invalid/videos/master.m3u8", [])
            jellyfinBackend.segmentsReady("A", [credits, outro])
            mpvController.positionChanged(230)
            compare(mpvController.seeks, [300, 600])
            mpvController.playbackEnded(1000, 1000, "eof")
            jellyfinBackend.segmentsReady("B", [outro])
            jellyfinBackend.segmentsReady("A", [])
            mpvController.positionChanged(230)
            compare(mpvController.seeks, [300, 600, 300])
            compare(jellyfinBackend.stops, ["A", "A"])
        }

        function test_buttonToOff() {
            var view = createTemporaryObject(player, root)
            verify(view)
            view.outroSkipSetting = "Off"
            jellyfinBackend.segmentsReady("A", [intro, outro])
            mpvController.positionChanged(110)
            verify(mpvController.prompt)
            mpvController.positionChanged(220)
            verify(!mpvController.prompt)
            mpvController.skipRequested()
            compare(mpvController.seeks, [])
        }

        function test_buttonRestoredOnTranscodeRetry() {
            verify(createTemporaryObject(player, root))
            jellyfinBackend.streamUrlReady("https://example.invalid/videos/direct", [])
            jellyfinBackend.segmentsReady("A", [intro])
            mpvController.positionChanged(110)
            verify(mpvController.prompt)
            mpvController.playbackEnded(110, 1000, "failed")
            jellyfinBackend.streamUrlReady("https://example.invalid/videos/master.m3u8", [])
            jellyfinBackend.segmentsReady("A", [intro])
            mpvController.positionChanged(120)
            verify(mpvController.prompt)
            mpvController.skipRequested()
            mpvController.skipRequested()
            verify(!mpvController.prompt)
            compare(mpvController.seeks, [200])
        }

        function test_transcodeAudioSwitchKeepsSkipsAndRestoresButton() {
            var view = createTemporaryObject(player, root)
            verify(view)
            view.audioStreams = [{language: "en"}, {language: "es"}]
            var url = "https://example.invalid/videos/master.m3u8"
            jellyfinBackend.streamUrlReady(url, [])
            jellyfinBackend.segmentsReady("A", [intro, outro])
            mpvController.positionChanged(210)
            mpvController.positionChanged(110)
            view.pendingTrackSwitch = "audio"
            mpvController.playbackEnded(110, 1000, "stopped")
            compare(view.audioIdx, 1)
            compare(view.pendingStartMs, 110)
            compare(jellyfinBackend.stops, ["A"])
            jellyfinBackend.streamUrlReady(url, [])
            mpvController.positionChanged(115)
            verify(mpvController.prompt)
            mpvController.positionChanged(215)
            compare(mpvController.seeks, [300])
            mpvController.playbackEnded(230, 1000, "stopped")
            compare(jellyfinBackend.stops, ["A", "A"])
        }

        function test_autoplayReturn_data() {
            return [
                {tag: "same season", expected: 1},
                {tag: "delayed page", paged: true, expected: 1},
                {tag: "moved by user", paged: true, moved: true, expected: 0},
                {tag: "filtered out", filter: "First", expected: 0},
                {tag: "other season", absent: true, expected: 0}
            ]
        }

        function test_autoplayReturn(data) {
            var view = createTemporaryObject(router, root)
            verify(view)
            view.forceActiveFocus()
            view.navigateTo("Items.qml", {itemType: "Episode", parentId: "season", recursive: false,
                            navListState: {filterText: data.filter || ""}}, {})
            keyClick(Qt.Key_Return)
            compare(view.currentParams.item.id, "A")
            keyClick(Qt.Key_Return)
            compare(view.currentParams.itemId, "A")
            mpvController.playbackEnded(10000, 10000, "eof")
            mpvController.playbackEnded(3000, 10000, "stopped")
            compare(view.currentParams.item.id, "B")
            compare(jellyfinBackend.stops, ["A", "B"])
            jellyfinBackend.more = !!data.paged
            if (data.paged || data.absent) jellyfinBackend.rows = [jellyfinBackend.first]
            keyClick(Qt.Key_Escape)
            var list = findChild(view, "jellyfinItemsList")
            verify(list)
            if (data.paged) {
                compare(list.currentIndex, 0)
                if (data.moved) keyClick(Qt.Key_Down)
                jellyfinBackend.itemsPageLoaded([jellyfinBackend.next], false, true)
            }
            compare(list.currentIndex, data.expected)
            if (data.filter) compare(list.count, 1)
            if (data.expected === 1) {
                jellyfinBackend.more = false
                jellyfinBackend.rows = [jellyfinBackend.next, jellyfinBackend.first]
                jellyfinBackend.watchHistoryChanged()
                compare(list.currentIndex, 0)
            }
        }
    }
}
