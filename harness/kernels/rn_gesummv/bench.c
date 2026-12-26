#include "bench.h"

void combo_matvec(double *out, const double *Q, double b2, long n, double *work, const double *P, double a1, const double *xv);
void ref_combo_matvec(double *out, const double *Q, double b2, long n, double *work, const double *P, double a1, const double *xv);

static long n;
static double *P, *Q, *work, *xv, *out;

static void setup(int large)
{
    n = large ? 3000 : 90;
    P = darr("P", n * n, IN);
    Q = darr("Q", n * n, IN);
    work = darr("work", n, SCRATCH);
    xv = darr("xv", n, IN);
    out = darr("out", n, OUT);
}

static void call(int ref)
{
    if (ref)
        ref_combo_matvec(out, Q, -0.75, n, work, P, 1.5, xv);
    else
        CALL(combo_matvec, out, Q, -0.75, n, work, P, 1.5, xv);
}
