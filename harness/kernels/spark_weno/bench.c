#include "hydro_bench.h"

void spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres,
                double *qm, double *qp);
void ref_spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres,
                    double *qm, double *qp);

static long n;
static double *q, *flat, *qm, *qp;

static void setup(int large)
{
    n = bench_cells(large);
    q = bench_state("q", n + 4);
    flat = darr("flat", n, IN);
    for (long i = 0; i < n; i++)
        flat[i] = 1.0;
    qm = darr("qm", 7 * n, OUT);
    qp = darr("qp", 7 * n, OUT);
}

static void call(int ref)
{
    if (ref)
        ref_spark_weno(n, q, flat, 1e-12, 1e-12, qm, qp);
    else
        CALL(spark_weno, n, q, flat, 1e-12, 1e-12, qm, qp);
}
