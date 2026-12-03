#include "bench.h"

void blend_product(double *P, const double *U, double s, const double *V, long rows, double t, long cols, long inner);
void ref_blend_product(double *P, const double *U, double s, const double *V, long rows, double t, long cols, long inner);

static long rows, cols, inner;
static double *P, *U, *V;

static void setup(int large)
{
    rows = large ? 1000 : 96;
    cols = large ? 1100 : 112;
    inner = large ? 900 : 80;
    P = darr("P", rows * cols, INOUT);
    U = darr("U", rows * inner, IN);
    V = darr("V", inner * cols, IN);
}

static void call(int ref)
{
    if (ref)
        ref_blend_product(P, U, 1.5, V, rows, -0.75, cols, inner);
    else
        CALL(blend_product, P, U, 1.5, V, rows, -0.75, cols, inner);
}
