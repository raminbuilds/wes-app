#include "include/WesSampler.h"
#include <stdatomic.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>
#define TSF_IMPLEMENTATION
#include "tsf.h"

enum { lanes = 6, block = 512, sampleRate = 44100 };
typedef struct Score {
    struct Score *next;
    int count, cursor, first, running;
    double beat, pickup, end;
    int attacks;
    WSEvent held[4*128], events[];
} Score;

struct WSSynth {
    tsf *voice[lanes];
    int preset[lanes];
    atomic_int target[lanes], tempo, repeat;
    _Atomic(float) gain[lanes][2];
    float current[lanes][2];
    _Atomic(double) position;
    _Atomic(float) tuning;
    float appliedTuning;
    _Atomic(Score *) pending, retired;
    Score *playing;
};

static void collect(WSSynth *s) {
    Score *p = atomic_exchange(&s->retired, NULL);
    while (p) {
        Score *next = p->next;
        free(p);
        p = next;
    }
}

void ws_free(WSSynth *s) {
    if (!s) return;
    collect(s);
    free(s->playing);
    free(atomic_load(&s->pending));
    for (int i=0; i<lanes; ++i) tsf_close(s->voice[i]);
    free(s);
}

WSSynth *ws_create(const char *path) {
    WSSynth *s = calloc(1, sizeof(*s));
    if (!s) return NULL;
    atomic_init(&s->pending, NULL);
    atomic_init(&s->retired, NULL);
    atomic_init(&s->tempo, 120);
    atomic_init(&s->repeat, 0);
    atomic_init(&s->position, 0);
    atomic_init(&s->tuning, 0);
    for (int i=0; i<lanes; ++i) {
        // Only PCM data and patch descriptions are shared across instruments.
        tsf *v = s->voice[i] = i ? tsf_copy(s->voice[0]) : tsf_load_filename(path);
        if (!v || !tsf_set_max_voices(v,64)) { ws_free(s); return NULL; }
        tsf_set_output(v, TSF_STEREO_UNWEAVED, sampleRate, 0);
        if (i < 4 && !tsf_channel_set_presetindex(v, 0, 0)) { ws_free(s); return NULL; }
        atomic_init(&s->target[i], 0);
        for (int c=0; c<2; ++c) atomic_init(&s->gain[i][c], 0);
    }
    return s;
}

int ws_patch(WSSynth *s, int part, int bank, int program) {
    if (part<0 || part>=lanes) return 0;
    int preset = tsf_get_presetindex(s->voice[part],bank,program);
    if (preset<0) return 0;
    atomic_store(&s->target[part],preset);
    return 1;
}
void ws_gain(WSSynth *s, int part, float gain, float pan) {
    if (part<0 || part>=lanes) return;
    atomic_store(&s->gain[part][0],gain*fminf(1,1-pan));
    atomic_store(&s->gain[part][1],gain*fminf(1,1+pan));
}
void ws_repeat(WSSynth *s, int repeat) { atomic_store(&s->repeat,repeat); }
void ws_reference(WSSynth *s, double hz) {
    if (hz >= 430 && hz <= 450) atomic_store(&s->tuning, (float)(12.0 * log2(hz / 440.0)));
}
void ws_tempo(WSSynth *s, int bpm) { if (bpm>0 && bpm<=300) atomic_store(&s->tempo,bpm); }
double ws_position(WSSynth *s) { return atomic_load(&s->position); }

// The control thread owns allocation and disposal. The render thread can take
// the latest complete score in a single exchange, even during a rapid seek.
static void publish(WSSynth *s, Score *score) {
    collect(s);
    free(atomic_exchange(&s->pending,score));
}
void ws_stop(WSSynth *s) {
    Score *p = calloc(1,sizeof(Score));
    if (p) publish(s,p);
}
int ws_play(WSSynth *s, const WSEvent *data, int count, double start, double pickup, double length, int repeat, int bpm) {
    if (!data || count<1 || length<=0 || start<0 || start>=pickup+length) return 0;
    Score *p = calloc(1,sizeof(Score)+sizeof(WSEvent)*(size_t)count);
    if (!p) return 0;
    p->count = count;
    p->pickup = pickup;
    p->end = pickup+length;
    p->beat = start;
    p->running = 1;
    // On resume, re-attack the notes that span the seek point.
    int offsets[lanes][128] = {{0}};
    for (int i=0; i<count; ++i) {
        WSEvent e = data[i];
        if (e.part<0 || e.part>=lanes || e.pitch<0 || e.pitch>127 || e.beat<0 ||
            !isfinite(e.beat) || (i && data[i-1].beat>e.beat)) { free(p); return 0; }
        p->events[i] = e;
        if (e.beat<pickup) ++p->first;
        if (e.beat<start) {
            ++p->cursor;
            offsets[e.part][e.pitch] = e.velocity ? i+1 : 0;
        }
    }
    for (int i=0; i<4; ++i) for (int n=0; n<128; ++n)
        if (offsets[i][n]) p->held[p->attacks++] = data[offsets[i][n]-1];
    ws_repeat(s,repeat);
    ws_tempo(s,bpm);
    publish(s,p);
    return 1;
}

static void trigger(WSSynth *s, WSEvent e) {
    if (e.part < 4) {
        if (e.velocity) tsf_channel_note_on(s->voice[e.part],0,e.pitch,e.velocity/127.0f);
        else tsf_channel_note_off(s->voice[e.part],0,e.pitch);
        return;
    }
    if (e.velocity) tsf_note_on(s->voice[e.part], s->preset[e.part], e.pitch, e.velocity/127.0f);
    else tsf_note_off(s->voice[e.part],s->preset[e.part],e.pitch);
}
static void mix(WSSynth *s, float *left, float *right, int n) {
    float scratch[2*block];
    float *out[2] = {left,right};
    for (int i=0; i<lanes; ++i) {
        if (!tsf_active_voice_count(s->voice[i])) {
            for (int c=0; c<2; ++c) s->current[i][c] = atomic_load(&s->gain[i][c]);
            continue;
        }
        tsf_render_float(s->voice[i],scratch,n,0);
        for (int c=0; c<2; ++c) {
            float g = s->current[i][c], dest = atomic_load(&s->gain[i][c]);
            float delta = (dest-g)/(float)n;
            for (int j=0; j<n; ++j) out[c][j] += scratch[c*n+j]*(g+=delta);
            s->current[i][c] = dest;
        }
    }
}

void ws_render(WSSynth *s, float *left, float *right, int frames) {
    memset(left,0,sizeof(float)*frames);
    memset(right,0,sizeof(float)*frames);
    Score *incoming = atomic_exchange(&s->pending,NULL);
    float tuning = atomic_load(&s->tuning);
    for (int i=0; i<lanes; ++i) {
        int target = atomic_load(&s->target[i]);
        if (i < 4) {
            if (incoming || target!=s->preset[i]) {
                tsf_channel_sounds_off_all(s->voice[i],0);
                tsf_channel_set_presetindex(s->voice[i],0,target);
            }
            if (tuning != s->appliedTuning) tsf_channel_set_tuning(s->voice[i],0,tuning);
        } else if (incoming || target!=s->preset[i]) tsf_reset(s->voice[i]);
        s->preset[i] = target;
        if (incoming) for (int c=0; c<2; ++c) s->current[i][c] = atomic_load(&s->gain[i][c]);
    }
    s->appliedTuning = tuning;
    if (incoming) {
        Score *old = s->playing;
        s->playing = incoming;
        if (old) {
            Score *head = atomic_load(&s->retired);
            do { old->next = head; } while (!atomic_compare_exchange_weak(&s->retired,&head,old));
        }
        for (int i=0; i<incoming->attacks; ++i)
            trigger(s,incoming->held[i]);
    }
    Score *p = s->playing;
    if (!p) return;
    double step = atomic_load(&s->tempo)/(60.0*sampleRate);
    while (frames>0) {
        int n = frames>block ? block : frames;
        if (p->running && p->beat+1e-9>=p->end) {
            if (atomic_load(&s->repeat)) {
                p->beat -= p->end-p->pickup;
                p->cursor = p->first;
            } else {
                p->beat = p->end;
                p->running = 0;
                for (int i=0; i<lanes; ++i) tsf_note_off_all(s->voice[i]);
            }
        }
        if (p->running) {
            while (p->cursor<p->count && p->events[p->cursor].beat<=p->beat+1e-9)
                trigger(s,p->events[p->cursor++]);
            double boundary = p->cursor==p->count ? p->end : fmin(p->end,p->events[p->cursor].beat);
            double distance = ceil((boundary-p->beat)/step-1e-8);
            if (distance<n) n = distance>1 ? (int)distance : 1;
            p->beat += n*step;
        }
        mix(s,left,right,n);
        left += n;
        right += n;
        frames -= n;
    }
    atomic_store(&s->position,p->beat);
}

// The UI publishes one atomic snapshot. The audio thread owns the fractional
// beat phase, so tempo edits never restart the current beat.
enum { clickFrames=2600, clickSounds=5 };
struct WMClick {
    _Atomic(uint64_t) config;
    atomic_int beat;
    double phase;
    int next, sample, sound, stress;
    float wave[clickSounds][3][clickFrames];
};
WMClick *wm_create(void) {
    WMClick *m=calloc(1,sizeof(*m));
    if (!m) return NULL;
    atomic_init(&m->config,0);
    atomic_init(&m->beat,-1);
    m->phase=1;
    uint32_t seed=1771;
    double last=0;
    for (int a=0;a<3;++a) for (int i=0;i<clickFrames;++i) {
        double t=i/(double)sampleRate, k=6.28318530718*t*(a==2?1.36:a==1?1:.86);
        double g=(a==2?.75:a==1?.45:.19)*fmin(1,t*6000)*fmin(1,(clickFrames-i)/300.);
        seed=seed*1664525u+1013904223u;
        double n=(int32_t)seed/2147483648., hiss=(n-last)*.5;
        last=n;
        m->wave[0][a][i]=g*exp(-109*t)*(.69*sin(830*k)+.31*sin(1880*k));
        m->wave[1][a][i]=g*exp(-48*t)*.82*sin(1090*k);
        m->wave[2][a][i]=g*exp(-156*t)*(.45*sin(1780*k)+.35*sin(2860*k)+.2*hiss);
        m->wave[3][a][i]=g*exp(-57*t)*(.5*sin(550*k)+.4*sin(836*k)+.1*sin(1672*k));
        m->wave[4][a][i]=g*exp(-65*t)*(.8*hiss+.2*sin(3900*k));
    }
    wm_set(m,100,4,1,0,0xab);
    return m;
}
void wm_free(WMClick *m){free(m);}
void wm_set(WMClick *m,int bpm,int beats,int divisions,int sound,uint32_t accents) {
    if (bpm<20||bpm>300||beats<1||beats>16||divisions<1||divisions>3||sound<0||sound>=clickSounds) return;
    atomic_store(&m->config,((uint64_t)accents<<32)|(sound<<16)|(divisions<<14)|(beats<<9)|bpm);
}
int wm_beat(WMClick *m){return atomic_load(&m->beat);}
void wm_render(WMClick *m,float *out,int frames) {
    uint64_t c=atomic_load(&m->config);
    int beats=(c>>9)&31;
    double step=(c&511)*((c>>14)&3)/(60.*sampleRate);
    for (int i=0;i<frames;++i) {
        if (m->phase>=1-1e-10) {
            m->phase-=1;
            int b=m->next>=beats?0:m->next;
            m->next=(b+1)%beats;
            m->sample=0; m->stress=(c>>(32+b*2))&3; m->sound=(c>>16)&7;
            atomic_store(&m->beat,b);
        }
        out[i]=(m->stress && m->sample<clickFrames)?m->wave[m->sound][m->stress-1][m->sample]:0;
        ++m->sample;
        m->phase+=step;
    }
}
