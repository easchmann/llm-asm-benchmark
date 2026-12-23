#include <math.h>

/*
 * C = alpha * A * A^T + beta * C
 *
 * C : n x n (row-major), only the lower triangle including the diagonal
 *     (j <= i) is read and updated; upper-triangle entries are untouched.
 * A : n x m (row-major).
 *
 * For each lower-triangular entry (i, j), the update is a dot product of
 * rows i and j of A, which are both contiguous, so the innermost loop has
 * unit stride for both operands.
 */
void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j, k;

    for (i = 0; i < n; i++) {
        const double *Ai = A + i * m;
        double *Ci = C + i * n;

        for (j = 0; j <= i; j++) {
            const double *Aj = A + j * m;
            double s = 0.0;

            for (k = 0; k < m; k++) {
                s += Ai[k] * Aj[k];
            }

            Ci[j] = alpha * s + beta * Ci[j];
        }
    }
}
