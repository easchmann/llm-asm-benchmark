#include <math.h>

/*
 * syrk: C = alpha * A * A^T + beta * C  (lower triangle of C, incl. diagonal)
 *
 * C : n x n, row-major (C[i*n + j])
 * A : n x m, row-major (A[i*m + k])
 *
 * Only entries with j <= i are written; the upper triangle of C is
 * left untouched.
 */
void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; i++) {
        const double *Ai = A + i * m;   /* row i of A */
        double *Ci = C + i * n;         /* row i of C */

        for (long j = 0; j <= i; j++) {
            const double *Aj = A + j * m;   /* row j of A */

            /* s = (A * A^T)[i][j] = sum_k A[i][k] * A[j][k] */
            double s = 0.0;
            for (long k = 0; k < m; k++) {
                s += Ai[k] * Aj[k];
            }

            Ci[j] = alpha * s + beta * Ci[j];
        }
    }
}
