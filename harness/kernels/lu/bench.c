#include "bench.h"

long lu(long n, double *A, long *ipiv);
long ref_lu(long n, double *A, long *ipiv);

static long n;
static double *A;
static long *ipiv, *result;

static void setup(int large)
{
    n = large ? 1000 : 96;
    A = darr("A", n * n, INOUT);
    ipiv = larr("ipiv", n, OUT);
    result = larr("result", 1, OUT);
    batchable = 0;   /* A is factorised in place */
}

static void call(int ref)
{
    result[0] = ref ? ref_lu(n, A, ipiv) : CALL(lu, n, A, ipiv);
}
