#include "hydro_bench.h"

void ni_faceflux(long n, const double *q, const long *shock, long hybrid, double tiny, double smalldens,
                 double smallpres, double cvisc, double *flux);
void ref_ni_faceflux(long n, const double *q, const long *shock, long hybrid, double tiny, double smalldens,
                     double smallpres, double cvisc, double *flux);

static long n, *shock;
static double *q, *flux;

static void setup(int large)
{
    n = bench_cells(large);
    q = bench_state("q", n + 2 * 3);
    shock = bench_shocks("shock", q + 7 * 2, n + 2);
    flux = darr("flux", 5 * (n + 1), OUT);
}

static void call(int ref)
{
    if (ref)
        ref_ni_faceflux(n, q, shock, 1, 1e-30, 1e-12, 1e-12, 0.1, flux);
    else
        CALL(ni_faceflux, n, q, shock, 1, 1e-30, 1e-12, 1e-12, 0.1, flux);
}
