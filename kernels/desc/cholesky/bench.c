#include "bench.h"
#include <math.h>

long cholesky(long n, double *A);
long ref_cholesky(long n, double *A);

static long n;
static double *A;
static long *result;

/* symmetric, with a diagonal larger than the sum of |off-diagonal| in its row: positive definite */
static void setup(int large)
{
    n = large ? 1000 : 96;
    A = darr("A", n * n, INOUT);
    for (long i = 0; i < n; i++) {
        double s = 0;
        for (long j = 0; j < n; j++) {
            if (j < i)
                A[i * n + j] = A[j * n + i];
            if (j != i)
                s += fabs(A[i * n + j]);
        }
        A[i * n + i] = s + 1;
    }
    result = larr("result", 1, OUT);
    batchable = 0;   /* A is factorised in place */
}

static void call(int ref)
{
    result[0] = ref ? ref_cholesky(n, A) : CALL(cholesky, n, A);
}
