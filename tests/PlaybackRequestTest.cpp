#include "player/PlaybackRequest.h"
#include <QtTest>

class PlaybackRequestTest : public QObject {
    Q_OBJECT

private slots:
    void unavailableNeverDispatches() {
        int calls = 0;
        auto send = [&calls](bool) { ++calls; return true; };
        QVERIFY(!requestPlaybackPause(1, false, true, true, send));
        QVERIFY(!requestPlaybackPause(1, true, false, true, send));
        QVERIFY(!requestPlaybackPause(0, true, true, false, send));
        QVERIFY(!requestPlaybackPause(2, true, true, true, send));
        QCOMPARE(calls, 0);
    }

    void repeatsDoNotToggleAndFailedWritesAreRejected() {
        QList<bool> requests;
        auto send = [&requests](bool paused) { requests.append(paused); return true; };
        for (int action : {1, 1, 0, 0})
            QVERIFY(requestPlaybackPause(action, true, true, true, send));
        QCOMPARE(requests, QList<bool>({true, true, false, false}));
        QVERIFY(!requestPlaybackPause(1, true, true, true, [](bool) { return false; }));
    }
};
QTEST_GUILESS_MAIN(PlaybackRequestTest)
#include "PlaybackRequestTest.moc"
