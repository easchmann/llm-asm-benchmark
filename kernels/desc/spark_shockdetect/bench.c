#include "hydro_bench.h"

void spark_shockdetect(long n, const double *q, double tiny, long *shock);
void ref_spark_shockdetect(long n, const double *q, double tiny, long *shock);

static long n, *shock;
static double *q;

static void setup(int large)
{
    n = bench_cells(large);
    q = bench_state("q", n + 2);
    shock = larr("shock", n, OUT);
}

static void call(int ref)
{
    if (ref)
        ref_spark_shockdetect(n, q, 1e-30, shock);
    else
        CALL(spark_shockdetect, n, q, 1e-30, shock);
}
