#include "hydro_bench.h"

void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid,
                   double tiny, double *flux);
void ref_spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid,
                       double tiny, double *flux);

static long n, *shock;
static double *qm, *qp, *flux;

static void setup(int large)
{
    n = bench_cells(large);
    qm = bench_state("qm", n + 2);   /* first-order face states: both faces of a cell hold the cell state */
    qp = bench_state("qp", n + 2);
    shock = bench_shocks("shock", qm, n + 2);
    flux = darr("flux", 5 * (n + 1), OUT);
}

static void call(int ref)
{
    if (ref)
        ref_spark_riemann(n, qm, qp, shock, 1, 1e-30, flux);
    else
        CALL(spark_riemann, n, qm, qp, shock, 1, 1e-30, flux);
}
