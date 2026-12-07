// Console test for the pad backend: prints connected pads for N seconds.
#include <stdio.h>
#include <stdarg.h>
#include "pads.h"

static void lg(const char *f, ...) {
    va_list a; va_start(a, f); vprintf(f, a); va_end(a); printf("\n"); fflush(stdout);
}

int main(int argc, char **argv) {
    int secs = argc > 1 ? atoi(argv[1]) : 5;
    hj_pads_config(argc > 2 ? atoi(argv[2]) : 0, argc > 3 ? (int)strtol(argv[3], 0, 0) : 0);
    hj_pads_start(lg);
    for (int t = 0; t < secs * 4; t++) {
        Sleep(250);
        int n = 0;
        char line[512]; int p = 0;
        for (int i = 0; i < HJ_MAX_PADS; i++) {
            HJPadState s;
            if (hj_pad_get(i, &s)) {
                n++;
                p += snprintf(line + p, sizeof line - p, " [%d b=%04x lx=%d ly=%d lt=%d]", i, s.buttons, s.lx, s.ly, s.lt);
            }
        }
        line[p] = 0;
        if (t % 4 == 3) { printf("t=%d pads=%d%s\n", t / 4 + 1, n, line); fflush(stdout); }
    }
    return 0;
}
