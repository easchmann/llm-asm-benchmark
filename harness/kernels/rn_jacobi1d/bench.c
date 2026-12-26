#include "bench.h"

void avg3_sweeps(double *w, long reps, double *u, long len);
void ref_avg3_sweeps(double *w, long reps, double *u, long len);

static long reps, len;
static double *u, *w;

static void setup(int large)
{
    reps = large ? 2 : 10;
    len = large ? 16L << 20 : 16384;
    u = darr("u", len, INOUT);
    w = darr("w", len, INOUT);
}

static void call(int ref)
{
    if (ref)
        ref_avg3_sweeps(w, reps, u, len);
    else
        CALL(avg3_sweeps, w, reps, u, len);
}
