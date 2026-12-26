#include "hydro_bench.h"

double spark_cfldt(long n, const double *q, double dx, double cfl);
double ref_spark_cfldt(long n, const double *q, double dx, double cfl);

static long n;
static double *q, *result;

static void setup(int large)
{
    n = bench_cells(large);
    q = bench_state("q", n);
    result = darr("result", 1, OUT);
}

static void call(int ref)
{
    result[0] = ref ? ref_spark_cfldt(n, q, 1.0 / n, 0.8) : CALL(spark_cfldt, n, q, 1.0 / n, 0.8);
}
