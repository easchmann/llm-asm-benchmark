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

        /* Row i of the result is:
             alpha * ( B_i + sum_{k > i} A(k, i) * B_k )
           using the ORIGINAL values of all rows of B.

           Accumulate the sum first, without scaling. Rows k > i have
           not been overwritten yet at this point (they are only read
           while processing rows i < k), so the source values are still
           the original ones. Row i itself has not been scaled yet, so
           its values are also still the original ones. */
        for (k = i + 1; k < m; k++) {
            double aik = A[k * m + i];
            const double *Bk = B + k * n;

            if (aik == 0.0)
                continue;

            for (j = 0; j < n; j++) {
                Bi[j] += aik * Bk[j];
            }
        }

        /* Scale the fully accumulated row by alpha, exactly once. */
        for (j = 0; j < n; j++) {
            Bi[j] *= alpha;
        }
    }
}
