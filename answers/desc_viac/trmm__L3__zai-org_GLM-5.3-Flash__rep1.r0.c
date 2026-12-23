#include <math.h>

/*
 * B := alpha * A^T * B
 *
 * A is an m x m unit lower triangular matrix stored row-major; only the
 * sub-diagonal entries (k > i for element (k, i)) are meaningful.
 * B is an m x n matrix stored row-major, overwritten with the result.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    long i, k, j;

    for (i = 0; i < m; i++) {
        double *Bi = B + i * n;

        /* Accumulate contributions from rows below: result row i is
           B_i + sum_{k > i} A(k, i) * B_k, then scaled by alpha.
           Rows k > i have not been overwritten yet at this point, so
           the source values are still the original ones. */
        for (k = i + 1; k < m; k++) {
            double aik = alpha * A[k * m + i];
            const double *Bk = B + k * n;

            if (aik == 0.0)
                continue;

            for (j = 0; j < n; j++) {
                Bi[j] += aik * Bk[j];
            }
        }

        /* Scale the accumulated row by alpha. */
        for (j = 0; j < n; j++) {
            Bi[j] *= alpha;
        }
    }
}
