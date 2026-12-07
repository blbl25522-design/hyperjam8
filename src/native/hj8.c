// HyperJam8 native part, loaded as xinput1_3.dll from the game folder.
//  1. Raises the game's hard player-slot limit (a global int, 4) to 8.
//  2. Lets the engine read 8 controllers: the engine's XInput poll is run twice per frame,
//     the second time with a second bank of controller states whose ControllerIds are 4..7.
//  3. Provides XInputGetState/SetState backed by Windows.Gaming.Input (no 4-pad limit).
#include <windows.h>
#include <stdio.h>
#include <stdarg.h>
#include <string.h>
#include "pads.h"

// ---- offsets for HyperJamSteam.exe (UE 4.22.2, Steam build of 2024-05-10) ----
#define RVA_SLOT_MAX 0x3A7CD04      // int32 used by AHyperGameState ctor / SetNumSlots (value 4)
#define RVA_SETNUMSLOTS_CMP 0xE04B9A // cmp edx, [rip+X] referencing RVA_SLOT_MAX
#define RVA_POLL_CALLSITE 0x127B48E  // call XInputInterface::SendControllerEvents
#define RVA_POLL_FUNC 0x12807A0
#define XI_STATES 0x20               // FControllerState ControllerStates[4], 0x100 each
#define XI_STATE_SIZE 0x100
#define XI_CONNECTED 0xE2
#define XI_CONTROLLERID 0xE4

static HMODULE g_self;
static BYTE *g_base;
static FILE *g_logf;
static CRITICAL_SECTION g_logcs;
static int g_players = 8;

void hj_log(const char *fmt, ...) {
    EnterCriticalSection(&g_logcs);
    if (g_logf) {
        SYSTEMTIME t; GetLocalTime(&t);
        fprintf(g_logf, "[%02d:%02d:%02d.%03d] ", t.wHour, t.wMinute, t.wSecond, t.wMilliseconds);
        va_list a; va_start(a, fmt); vfprintf(g_logf, fmt, a); va_end(a);
        fputc('\n', g_logf); fflush(g_logf);
    }
    LeaveCriticalSection(&g_logcs);
}

// ---------------------------------------------------------------- poll banking
typedef void (*PollFn)(BYTE *self);
static PollFn g_origPoll;
static volatile LONG g_bank; // 0: pads 0-3, 1: pads 4-7
static BYTE g_bank1[4 * XI_STATE_SIZE];
static int g_bank1Ready;
static int g_loggedIds;

static void hooked_poll(BYTE *self) {
    if (!g_loggedIds) {
        g_loggedIds = 1;
        hj_log("first poll: ControllerIds %d %d %d %d", *(int *)(self + XI_STATES + XI_CONTROLLERID),
               *(int *)(self + XI_STATES + XI_STATE_SIZE + XI_CONTROLLERID),
               *(int *)(self + XI_STATES + 2 * XI_STATE_SIZE + XI_CONTROLLERID),
               *(int *)(self + XI_STATES + 3 * XI_STATE_SIZE + XI_CONTROLLERID));
    }
    // Our XInputGetState is cheap, so always poll every slot (picks up hot-plugged pads).
    self[0] = 1;
    g_bank = 0;
    g_origPoll(self);
    BYTE attached = self[1];
    if (g_players > 4) {
        BYTE bank0[sizeof g_bank1];
        memcpy(bank0, self + XI_STATES, sizeof bank0);
        if (!g_bank1Ready) {
            memcpy(g_bank1, bank0, sizeof g_bank1);
            for (int i = 0; i < 4; i++) {
                BYTE *s = g_bank1 + i * XI_STATE_SIZE;
                *(int *)(s + XI_CONTROLLERID) = *(int *)(bank0 + i * XI_STATE_SIZE + XI_CONTROLLERID) + 4;
                s[XI_CONNECTED] = 0;
            }
            g_bank1Ready = 1;
        }
        memcpy(self + XI_STATES, g_bank1, sizeof g_bank1);
        self[0] = 1;
        g_bank = 1;
        g_origPoll(self);
        g_bank = 0;
        memcpy(g_bank1, self + XI_STATES, sizeof g_bank1);
        memcpy(self + XI_STATES, bank0, sizeof bank0);
        self[1] |= attached;
    }
}

// ---------------------------------------------------------------- patching
static int bytes_eq(const BYTE *p, const char *hex) {
    for (; *hex; hex += 2, p++) {
        unsigned v; sscanf(hex, "%2x", &v);
        if (*p != (BYTE)v) return 0;
    }
    return 1;
}

static void *alloc_near(BYTE *target) {
    SYSTEM_INFO si; GetSystemInfo(&si);
    ULONG_PTR gran = si.dwAllocationGranularity;
    for (ULONG_PTR off = 0x10000000; off < 0x7FF00000; off += gran * 16) {
        BYTE *cand[2] = {target - off, target + off};
        for (int k = 0; k < 2; k++) {
            ULONG_PTR a = (ULONG_PTR)cand[k] & ~(gran - 1);
            void *p = VirtualAlloc((void *)a, 0x1000, MEM_COMMIT | MEM_RESERVE, PAGE_EXECUTE_READWRITE);
            if (p) {
                LONGLONG d = (BYTE *)p - target;
                if (d > -0x7FF00000LL && d < 0x7FF00000LL) return p;
                VirtualFree(p, 0, MEM_RELEASE);
            }
        }
    }
    return 0;
}

static int write_mem(void *dst, const void *src, SIZE_T n) {
    DWORD old;
    if (!VirtualProtect(dst, n, PAGE_EXECUTE_READWRITE, &old)) return 0;
    memcpy(dst, src, n);
    VirtualProtect(dst, n, old, &old);
    FlushInstructionCache(GetCurrentProcess(), dst, n);
    return 1;
}

static void read_config(void) {
    char path[MAX_PATH];
    GetModuleFileNameA(g_self, path, MAX_PATH);
    char *s = strrchr(path, '\\');
    if (s) strcpy(s + 1, "HJ8.ini");
    int p = GetPrivateProfileIntA("HyperJam8", "MaxPlayers", 8, path);
    if (p < 4) p = 4;
    if (p > 8) p = 8;
    g_players = p;
    char v[16];
    GetPrivateProfileStringA("HyperJam8", "VirtualPads", "auto", v, sizeof v, path);
    int mode = (_stricmp(v, "on") == 0 || strcmp(v, "1") == 0) ? 1 : (_stricmp(v, "off") == 0 || strcmp(v, "0") == 0) ? 2 : 0;
    hj_pads_config(mode, GetPrivateProfileIntA("HyperJam8", "TestRealPid", 0, path));
}

static DWORD WINAPI init_thread(LPVOID unused) {
    (void)unused;
    g_base = (BYTE *)GetModuleHandleW(NULL);
    // SteamStub decrypts .text after the loader runs; wait until the code we patch is readable.
    BYTE *call = g_base + RVA_POLL_CALLSITE;
    int ok = 0;
    for (int i = 0; i < 6000; i++) {
        if (bytes_eq(call, "E80D530000") && bytes_eq(g_base + RVA_POLL_FUNC, "488BC448895810")) { ok = 1; break; }
        Sleep(5);
    }
    if (!ok) { hj_log("ERROR: game code not recognised (different game version?). Mod disabled."); return 0; }
    hj_log("game code recognised, base %p, max players %d", g_base, g_players);

    // 1. slot limit
    int *slotMax = (int *)(g_base + RVA_SLOT_MAX);
    BYTE *cmp = g_base + RVA_SETNUMSLOTS_CMP;
    int ripTarget = (int)((cmp + 6 + *(int *)(cmp + 2)) - g_base);
    if (cmp[0] == 0x3B && cmp[1] == 0x15 && ripTarget == RVA_SLOT_MAX && *slotMax == 4) {
        int v = g_players;
        write_mem(slotMax, &v, 4);
        hj_log("player slot limit 4 -> %d", *slotMax);
    } else {
        hj_log("ERROR: slot limit signature mismatch (value %d, target %x)", *slotMax, ripTarget);
    }

    // 2. controller banking
    if (g_players > 4) {
        BYTE *stub = alloc_near(call);
        if (!stub) { hj_log("ERROR: no memory near the game image for the hook"); return 0; }
        BYTE jmp[14] = {0xFF, 0x25, 0, 0, 0, 0};
        void *h = (void *)hooked_poll;
        memcpy(jmp + 6, &h, 8);
        memcpy(stub, jmp, sizeof jmp);
        g_origPoll = (PollFn)(g_base + RVA_POLL_FUNC);
        int rel = (int)(stub - (call + 5));
        if (write_mem(call + 1, &rel, 4)) hj_log("controller poll hooked: 8 controllers enabled");
        else hj_log("ERROR: could not patch controller poll");
    }
    return 0;
}

// ---------------------------------------------------------------- XInput exports
typedef struct { DWORD dwPacketNumber; WORD wButtons; BYTE bLT, bRT; SHORT LX, LY, RX, RY; } XSTATE;
typedef struct { WORD l, r; } XVIB;
typedef struct { BYTE Type, SubType; WORD Flags; WORD wButtons; BYTE bLT, bRT; SHORT LX, LY, RX, RY; XVIB Vibration; } XCAPS;

static int map_index(DWORD i) { return (int)i + (g_bank ? 4 : 0); }

__declspec(dllexport) DWORD WINAPI XInputGetState(DWORD i, XSTATE *s) {
    if (!s || i > 3) return ERROR_BAD_ARGUMENTS;
    HJPadState p;
    if (!hj_pad_get(map_index(i), &p)) return ERROR_DEVICE_NOT_CONNECTED;
    s->dwPacketNumber = p.packet;
    memcpy(&s->wButtons, &p.buttons, 12);
    return ERROR_SUCCESS;
}

__declspec(dllexport) DWORD WINAPI XInputGetStateEx(DWORD i, XSTATE *s) { return XInputGetState(i, s); }

__declspec(dllexport) DWORD WINAPI XInputSetState(DWORD i, XVIB *v) {
    if (!v || i > 3) return ERROR_BAD_ARGUMENTS;
    HJPadState p;
    if (!hj_pad_get(map_index(i), &p)) return ERROR_DEVICE_NOT_CONNECTED;
    hj_pad_rumble(map_index(i), v->l, v->r);
    return ERROR_SUCCESS;
}

__declspec(dllexport) DWORD WINAPI XInputGetCapabilities(DWORD i, DWORD flags, XCAPS *c) {
    (void)flags;
    if (!c || i > 3) return ERROR_BAD_ARGUMENTS;
    HJPadState p;
    if (!hj_pad_get(map_index(i), &p)) return ERROR_DEVICE_NOT_CONNECTED;
    memset(c, 0, sizeof *c);
    c->Type = 1; c->SubType = 1; c->wButtons = 0xF3FF; c->bLT = c->bRT = 255;
    c->LX = c->LY = c->RX = c->RY = (SHORT)0xFFC0; c->Vibration.l = c->Vibration.r = 0xFFFF;
    return ERROR_SUCCESS;
}

__declspec(dllexport) void WINAPI XInputEnable(BOOL e) { (void)e; }

__declspec(dllexport) DWORD WINAPI XInputGetDSoundAudioDeviceGuids(DWORD i, GUID *a, GUID *b) {
    (void)i; if (a) memset(a, 0, sizeof *a); if (b) memset(b, 0, sizeof *b);
    return ERROR_DEVICE_NOT_CONNECTED;
}

__declspec(dllexport) DWORD WINAPI XInputGetBatteryInformation(DWORD i, BYTE type, BYTE *info) {
    (void)type;
    HJPadState p;
    if (i > 3 || !info) return ERROR_BAD_ARGUMENTS;
    if (!hj_pad_get(map_index(i), &p)) return ERROR_DEVICE_NOT_CONNECTED;
    info[0] = 1; info[1] = 3; // wired, full
    return ERROR_SUCCESS;
}

__declspec(dllexport) DWORD WINAPI XInputGetKeystroke(DWORD i, DWORD r, void *k) {
    (void)i; (void)r; (void)k;
    return ERROR_EMPTY;
}

BOOL WINAPI DllMain(HINSTANCE h, DWORD reason, LPVOID r) {
    (void)r;
    if (reason == DLL_PROCESS_ATTACH) {
        g_self = h;
        DisableThreadLibraryCalls(h);
        InitializeCriticalSection(&g_logcs);
        char path[MAX_PATH];
        GetModuleFileNameA(h, path, MAX_PATH);
        char *s = strrchr(path, '\\');
        if (s) strcpy(s + 1, "HJ8.log");
        g_logf = fopen(path, "w");
        read_config();
        hj_log("HyperJam8 native loaded");
        hj_pads_start(hj_log);
        CloseHandle(CreateThread(0, 0, init_thread, 0, 0, 0));
    }
    return TRUE;
}
