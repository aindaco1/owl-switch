#if SIRI_PREVIEW && os(macOS) && arch(arm64) && compiler(>=6.4) && canImport(AppIntents, _version: 301.2.12.2)
import AppIntents

@available(macOS 27.3, *)
private enum PlaybackFailure: LocalizedError {
    case unavailable
    var errorDescription: String? {
        "Open a local item without a separate soundtrack in OwlSwitch and try again."
    }
}

@available(macOS 27.3, *)
@AppIntent(.tool)
struct PauseLocalPlaybackIntent: AppIntent {
    static let title: LocalizedStringResource = "Pause Local Playback"
    static let description = IntentDescription("Pause the loaded local item in OwlSwitch without changing the queue.")
    static var supportedModes: IntentModes { .foreground }
    @MainActor func perform() async throws -> some IntentResult {
        try Task.checkCancellation()
        guard dw_siri_playback(1) == 1 else { throw PlaybackFailure.unavailable }
        return .result()
    }
}

@available(macOS 27.3, *)
@AppIntent(.tool)
struct ResumeLocalPlaybackIntent: AppIntent {
    static let title: LocalizedStringResource = "Resume Local Playback"
    static let description = IntentDescription("Resume the loaded local item in OwlSwitch without starting a new session.")
    static var supportedModes: IntentModes { .foreground }
    @MainActor func perform() async throws -> some IntentResult {
        try Task.checkCancellation()
        guard dw_siri_playback(0) == 1 else { throw PlaybackFailure.unavailable }
        return .result()
    }
}

@available(macOS 27.3, *)
@AppIntent(.tool)
struct ReplayLocalMomentIntent: AppIntent {
    static let title: LocalizedStringResource = "Replay the Last Ten Seconds"
    static let description = IntentDescription("Seek back ten seconds in the current local item without changing the queue or pause setting.")
    static var supportedModes: IntentModes { .foreground }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @MainActor func perform() async throws -> some IntentResult {
        try Task.checkCancellation()
        guard dw_siri_replay() == 1 else { throw PlaybackFailure.unavailable }
        return .result()
    }
}

@available(macOS 27.3, *)
@AppIntent(.tool)
struct PromoteKaraokeSongIntent: AppIntent {
    static let title: LocalizedStringResource = "Move the Last Karaoke Song Up Next"
    static let description = IntentDescription("Move the final queued karaoke song immediately after the one playing. Leave the playing entry in place.")
    static var supportedModes: IntentModes { .foreground }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @MainActor func perform() async throws -> some IntentResult {
        try Task.checkCancellation()
        guard dw_siri_promote_song() == 1 else { throw QueueFailure.unavailable }
        return .result()
    }
    enum QueueFailure: LocalizedError {
        case unavailable
        var errorDescription: String? { "Play a karaoke song with at least two more songs waiting, and try again between transitions." }
    }
}
#endif
