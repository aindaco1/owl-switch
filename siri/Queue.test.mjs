import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import assert from 'node:assert/strict';
import test from 'node:test';

const source = readFileSync(new URL('../modules/karaoke/views/Player.qml', import.meta.url), 'utf8');
const move = source.slice(source.indexOf('    function promoteLastSong()'), source.indexOf('    function syncQueue('));

function execute(overrides = {}, writable = true) {
    const queue = ['past', 'current', 'next', 'last'].map(entryId => ({ entryId }));
    const persisted = [...queue];
    const events = [];
    const state = {
        queue, currentQueueIndex: 1, currentEntryId: 'current', loadedEntryId: 'current',
        leaving: false, playbackErrorVisible: false, pendingEndedEntryId: '',
        transitionTargetEntryId: '', usingTransitionOutput: false,
        karaokeBackend: {
            getQueue: () => persisted,
            moveQueueEntry(from, to) {
                if (!writable) return false;
                persisted.splice(to, 0, ...persisted.splice(from, 1));
                return true;
            }
        },
        browser: { moveMode: false, queueEntryMoved: (from, to) => events.push([from, to]) },
        ...overrides,
    };
    const accepted = runInNewContext(move + '\npromoteLastSong()', state);
    return { accepted, events, ids: persisted.map(entry => entry.entryId) };
}
test('only upcoming entries move and the player gets the same move', () => {
    assert.deepEqual(execute(), { accepted: true, events: [[3, 2]], ids: ['past', 'current', 'last', 'next'] });
});
test('one upcoming song, stale or busy queues and failed saves cannot move the player', () => {
    for (const result of [
        execute({ currentEntryId: 'next', loadedEntryId: 'next', currentQueueIndex: 2 }),
        execute({ transitionTargetEntryId: 'next' }), execute({ loadedEntryId: 'past' }),
        execute({ pendingEndedEntryId: 'current' }), execute({ browser: { moveMode: true } }),
        execute({ queue: ['past', 'current', 'next', 'different'].map(entryId => ({ entryId })) }),
        execute({}, false),
    ]) {
        assert.deepEqual(result, { accepted: false, events: [], ids: ['past', 'current', 'next', 'last'] });
    }
});
