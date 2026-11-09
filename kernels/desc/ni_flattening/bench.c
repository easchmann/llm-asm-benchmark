#include "hydro_bench.h"

void ni_flattening(long n, const double *q, double *flat);
void ref_ni_flattening(long n, const double *q, double *flat);

static long n;
static double *q, *flat;

static void setup(int large)
{
    n = bench_cells(large);
    q = bench_state("q", n + 2 * 2);
    flat = darr("flat", n, OUT);
}

static void call(int ref)
{
    if (ref)
        ref_ni_flattening(n, q, flat);
    else
        CALL(ni_flattening, n, q, flat);
}
