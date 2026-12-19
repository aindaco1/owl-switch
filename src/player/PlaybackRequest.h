#pragma once

// A missing owner or connection must never leave a command for the next session.
template<typename Send>
bool requestPlaybackPause(int action, bool soleOwner, bool playing, bool connected, Send send)
{
    if (!soleOwner || !playing || !connected || (action != 0 && action != 1))
        return false;
    return send(action == 1);
}
