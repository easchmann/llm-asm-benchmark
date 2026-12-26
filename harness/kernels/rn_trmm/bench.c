#include "bench.h"

void tri_left_apply(double *X, long cols, const double *L, double factor, long dim);
void ref_tri_left_apply(double *X, long cols, const double *L, double factor, long dim);

static long dim, cols;
static double *L, *X;

static void setup(int large)
{
    dim = large ? 1200 : 96;
    cols = large ? 1300 : 112;
    L = darr("L", dim * dim, IN);
    X = darr("X", dim * cols, INOUT);
    batchable = 0;
}

static void call(int ref)
{
    if (ref)
        ref_tri_left_apply(X, cols, L, 1.5, dim);
    else
        CALL(tri_left_apply, X, cols, L, 1.5, dim);
}
