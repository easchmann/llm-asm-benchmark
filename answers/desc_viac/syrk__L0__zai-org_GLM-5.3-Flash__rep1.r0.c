#include <math.h>

/*
 * syrk: C = beta*C + alpha * A * A^T  (lower triangle only, including diagonal)
 *
 * C is n x n, A is n x m, both row-major.
 * Only entries with j <= i are written; upper-triangle entries of C are
 * left unchanged.
 *
 * The reference triple loop is reordered for efficiency:
 *   for each row i:
 *     for each column j <= i:
 *       C[i][j] = beta * C[i][j] + alpha * dot(A_row_i, A_row_j)
 *
 * This keeps row i of A in cache while all j <= i are processed, and for
 * each (i, j) pair the inner loop over k streams contiguously through
 * both rows of A.
 */
void syrk(long n, long m, double alpha, double beta,
          double *restrict C, const double *restrict A)
{
    for (long i = 0; i < n; i++) {
        const double *Ai = A + i * m;
        double *Ci = C + i * n;

        for (long j = 0; j <= i; j++) {
            const double *Aj = A + j * m;

            double s = 0.0;
            for (long k = 0; k < m; k++) {
                s += Ai[k] * Aj[k];
            }

            Ci[j] = beta * Ci[j] + alpha * s;
        }
    }
}
