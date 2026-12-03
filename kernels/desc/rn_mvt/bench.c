#include "bench.h"

void cross_accumulate(const double *b, double *v, long n, const double *K, double *u, const double *c);
void ref_cross_accumulate(const double *b, double *v, long n, const double *K, double *u, const double *c);

static long n;
static double *K, *b, *c, *u, *v;

static void setup(int large)
{
    n = large ? 4000 : 120;
    u = darr("u", n, INOUT);
    v = darr("v", n, INOUT);
    b = darr("b", n, IN);
    c = darr("c", n, IN);
    K = darr("K", n * n, IN);
}

static void call(int ref)
{
    if (ref)
        ref_cross_accumulate(b, v, n, K, u, c);
    else
        CALL(cross_accumulate, b, v, n, K, u, c);
}
