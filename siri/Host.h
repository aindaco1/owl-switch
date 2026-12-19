#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
int32_t dw_siri_playback(int32_t paused);
int32_t dw_siri_replay(void);
int32_t dw_siri_promote_song(void);
#ifdef __cplusplus
}
#endif
