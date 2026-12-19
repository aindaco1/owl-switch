#pragma once
#include <QObject>
#include <QProcess>
#include <QLocalSocket>
#include <QTimer>
#include <QJsonArray>
#include <QJsonObject>
#include <QVariantMap>
#include <QTemporaryDir>
#include <memory>

#ifdef Q_OS_LINUX
#include <xf86drm.h>
#include <xf86drmMode.h>

struct DrmSavedState {
    uint32_t crtcId      = 0;
    uint32_t connectorId = 0;
    uint32_t fbId        = 0;
    int      x           = 0;
    int      y           = 0;
    drmModeModeInfo mode = {};
    bool     valid       = false;
};
#endif

class MpvController : public QObject {
    Q_OBJECT
    Q_PROPERTY(int position    READ position    NOTIFY positionChanged)
    Q_PROPERTY(int duration    READ duration    NOTIFY durationChanged)
    Q_PROPERTY(int playlistPos READ playlistPos NOTIFY playlistPosChanged)
    Q_PROPERTY(QString currentPath READ currentPath NOTIFY currentPathChanged)

public:
    explicit MpvController(const QString &appRoot, class AppCore *appCore = nullptr,
                           QObject *parent = nullptr, bool isolated = false);
    ~MpvController() override;

    int position()    const { return m_position;    }
    int duration()    const { return m_duration;    }
    int playlistPos() const { return m_playlistPos; }
    QString currentPath() const { return m_currentPath; }
    void setPlaybackDisplay(int index, bool separateFromController) {
        m_playbackScreenIndex = index;
        m_separatePlaybackScreen = separateFromController;
    }

    Q_INVOKABLE void loadAndPlay(const QString &url, float startSeconds,
                                  int audioTrack, int subTrack,
                                  const QStringList &subFiles = {},
                                  bool loop = false,
                                  int playlistStart = -1,
                                  float transcodeOffsetSec = 0.0f,
                                  const QString &plexToken = {},
                                  bool muteAudio = false,
                                  const QString &oscMode = {},
                                  bool shuffle = false,
                                  const QStringList &httpHeaderFields = {},
                                  const QString &videoFilters = {},
                                  const QStringList &inputBindings = {});
    // Preferred QML entry point. Named options keep module call sites stable as
    // playback capabilities grow; loadAndPlay remains as a compatibility API.
    Q_INVOKABLE void loadAndPlayWithOptions(const QString &url, const QVariantMap &options = {});
    Q_INVOKABLE void stop();
    void stopImmediately();
    void setPaused(bool paused);
    void setVolume(double volume);
    bool running() const;
#ifdef OWL_SIRI_PREVIEW
    bool requestDirectPause(int action, bool soleOwner);
    bool requestDirectReplay(bool soleOwner);
#endif
    Q_INVOKABLE void seekTo(int positionMs);
    Q_INVOKABLE void sendKey(const QString &key);
    Q_INVOKABLE void setVideoFilters(const QString &filters);
    Q_INVOKABLE void showText(const QString &text, int durationMs = 4000);
    Q_INVOKABLE void showTrackOverlay(const QVariantMap &track,
                                      const QString &heading,
                                      int durationMs = 15000);
    Q_INVOKABLE void clearTrackOverlay();
    Q_INVOKABLE void showOsdSkipPrompt();
    Q_INVOKABLE void clearOsdPrompt();
    // Applies file-specific track choices after a playlist item loads. This is
    // intentionally narrower than exposing arbitrary mpv commands to QML.
    Q_INVOKABLE void selectPlaybackTracks(int audioTrack, int subtitleTrack,
                                          const QStringList &subtitleFiles = {});
    Q_INVOKABLE void appendPlaylistItem(const QString &url);
    Q_INVOKABLE void playPlaylistItem(int index);
    Q_INVOKABLE void replacePlaylistItem(int index, const QString &url);
    // Reuses the active mpv process for module-owned channel/clip switching.
    // Returns false when no reusable playback session exists.
    Q_INVOKABLE bool replaceCurrentMedia(const QString &url);
    Q_INVOKABLE void removePlaylistItem(int index);
    Q_INVOKABLE void movePlaylistItem(int fromIndex, int toIndex);
    Q_INVOKABLE void clearPlaylistExceptCurrent();

signals:
    void positionChanged(int ms);
    void durationChanged(int ms);
    void playlistPosChanged(int pos);
    void currentPathChanged(const QString &path);
    void mpvKeyPressed(const QString &key);
    void skipRequested();
    void subtitleCycleRequested();
    void audioCycleRequested();
    void playbackItemLoaded(int playlistIndex);
    void playbackReady();
    void playbackItemEnded(int playlistIndex, const QString &reason, const QString &error);
    // Emitted exactly once when the mpv process exits. `reason` is "eof",
    // "stopped", or "failed". New module players should handle this signal so
    // no terminal playback case is accidentally omitted.
    void playbackEnded(int finalPositionMs, int finalDurationMs, const QString &reason);
    // Emitted when mpv exits normally (user quit or end of file).
    // Compatibility signals for older hidden/custom modules.
    void playbackFinished(int finalPositionMs, int finalDurationMs);
    // Emitted when mpv exits with an error.
    // Player.qml uses this to retry with transcoding.
    void playbackFailed();

private slots:
    void onProcessFinished();
    void tryConnectIpc();
    void onIpcReadyRead();

private:
    void resetFileState();
    bool sendCommand(const QJsonArray &args);
    void sendNamedCommand(const QJsonObject &command);
    void sendPlaylistCommand(const QJsonArray &args);
    void doHeadlessRestore(int pos, int dur);
    bool detectHeadlessMode() const;
    int  getActiveVt() const;
    int  findFreeVt() const;
    int  findQtDrmFd() const;
    void switchToVt(int vt);
    QString writeHttpHeaderConfig(const QStringList &httpHeaderFields);
    void removeHttpHeaderConfig();
    void writeInputConfig(const QStringList &inputBindings = {});
#ifdef Q_OS_LINUX
    void saveDrmCrtcState(int fd);
    void restoreDrmCrtcState(int fd);
#endif

    QProcess     *m_process        = nullptr;
    QLocalSocket *m_ipc            = nullptr;
    QTimer       *m_connectTimer   = nullptr;
    QTimer       *m_watchdogTimer  = nullptr;
    QTimer       *m_trackOverlayTimer = nullptr;
    qint64        m_lastIpcEventMs = 0;
    QString       m_appRoot;
    std::unique_ptr<QTemporaryDir> m_privateDirectory;
    AppCore       *m_appCore = nullptr;
    QString       m_socketPath;
    QString       m_inputConfPath;
    QString       m_logFilePath;
    QString       m_httpHeaderConfPath;
    QString       m_lastEndFileReason;
    QString       m_lastEndFileError;
    QString       m_currentPath;
    QList<QJsonArray> m_pendingPlaylistCommands;
    int           m_position     = 0;
    int           m_duration     = 0;
    int           m_playlistPos  = -1;
    int           m_playbackScreenIndex = -1;
    bool          m_separatePlaybackScreen = false;
    bool          m_headlessMode = false;
    bool          m_pendingStartClear = false;
    bool          m_paused = false;
    bool          m_muteAudio = false;
    bool          m_audioOnly = false;
    bool          m_terminalEmitted = false;
    quint64       m_generation = 0;
    int           m_previousVt   = -1;
    int           m_qtDrmFd      = -1;
#ifdef Q_OS_LINUX
    DrmSavedState m_savedDrm     = {};
#endif
};
