#include "bench.h"

void fwd_bwd_apply(const double *w, double *g, const double *M, long cols, double *h, const double *z, long rows);
void ref_fwd_bwd_apply(const double *w, double *g, const double *M, long cols, double *h, const double *z, long rows);

static long rows, cols;
static double *M, *w, *z, *g, *h;

static void setup(int large)
{
    rows = large ? 4200 : 130;
    cols = large ? 3800 : 110;
    M = darr("M", rows * cols, IN);
    w = darr("w", cols, IN);
    z = darr("z", rows, IN);
    g = darr("g", rows, OUT);
    h = darr("h", cols, OUT);
}

static void call(int ref)
{
    if (ref)
        ref_fwd_bwd_apply(w, g, M, cols, h, z, rows);
    else
        CALL(fwd_bwd_apply, w, g, M, cols, h, z, rows);
}
