#ifndef WES_SAMPLER_H
#define WES_SAMPLER_H
#include <stdint.h>
typedef struct WSSynth WSSynth;
typedef struct { double beat; int32_t part, pitch, velocity; } WSEvent;
WSSynth *ws_create(const char *path);
void ws_free(WSSynth *);
int ws_patch(WSSynth *, int part, int bank, int program);
void ws_gain(WSSynth *, int part, float gain, float pan);
void ws_repeat(WSSynth *, int repeat);
void ws_reference(WSSynth *, double hz);
void ws_tempo(WSSynth *, int bpm);
double ws_position(WSSynth *);
int ws_play(WSSynth *, const WSEvent *events, int count, double start, double pickup, double length, int repeat, int bpm);
void ws_stop(WSSynth *);
void ws_render(WSSynth *, float *left, float *right, int frames);

typedef struct WMClick WMClick;
WMClick *wm_create(void);
void wm_free(WMClick *);
void wm_set(WMClick *,int bpm,int beats,int divisions,int sound,uint32_t accents);
int wm_beat(WMClick *);
void wm_render(WMClick *,float *output,int frames);
#endif
