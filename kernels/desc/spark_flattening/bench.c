#include "hydro_bench.h"

void spark_flattening(long n, const double *q, double *flat);
void ref_spark_flattening(long n, const double *q, double *flat);

static long n;
static double *q, *flat;

static void setup(int large)
{
    n = bench_cells(large);
    q = bench_state("q", n + 2 * 3);
    flat = darr("flat", n, OUT);
}

static void call(int ref)
{
    if (ref)
        ref_spark_flattening(n, q, flat);
    else
        CALL(spark_flattening, n, q, flat);
}
