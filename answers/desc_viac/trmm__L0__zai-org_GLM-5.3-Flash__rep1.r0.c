#include <stddef.h>

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; i++) {
        double *Bi = B + (long)i * n;

        /*
         * For row i of B, accumulate the contributions
         *   B[i][j] += A[k][i] * B[k][j]   for k = i+1 .. m-1.
         * Looping over k in the outer position and j innermost keeps
         * accesses to B[k][j] contiguous in memory (row-major B), which
         * is cache friendly. Since k is visited in increasing order,
         * the accumulation order per element (i, j) is identical to the
         * reference triple loop, so results match bitwise.
         */
        for (long k = i + 1; k < m; k++) {
            double aik = A[(long)k * m + i];
            const double *Bk = B + (long)k * n;
            for (long j = 0; j < n; j++) {
                Bi[j] += aik * Bk[j];
            }
        }

        /* Finally scale row i of B by alpha. */
        for (long j = 0; j < n; j++) {
            Bi[j] *= alpha;
        }
    }
}
