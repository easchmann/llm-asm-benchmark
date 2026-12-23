#include <stddef.h>
#include <math.h>

/* Blocked rank-k update: for the lower triangle (including diagonal),
   C = beta*C + alpha*A*A^T, where C is n x n and A is n x m (row-major). */

#define KS_BLOCK_I 64L
#define KS_BLOCK_J 64L
#define KS_BLOCK_K 64L

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i0, j0, k0, i, j, k;

    if (n <= 0 || m <= 0) {
        return;
    }

    /* Handle degenerate scaling quickly for rows/entries touched. */
    if (alpha == 0.0) {
        if (beta == 1.0) {
            return; /* nothing to do */
        }
        for (i = 0; i < n; i++) {
            double *Crow = C + (size_t)i * (size_t)n;
            for (j = 0; j <= i; j++) {
                Crow[j] = beta * Crow[j];
            }
        }
        return;
    }

    for (i0 = 0; i0 < n; i0 += KS_BLOCK_I) {
        const long iend = (i0 + KS_BLOCK_I < n) ? i0 + KS_BLOCK_I : n;

        for (j0 = 0; j0 <= i0; j0 += KS_BLOCK_J) {
            const long jend = (j0 + KS_BLOCK_J < n) ? j0 + KS_BLOCK_J : n;

            for (k0 = 0; k0 < m; k0 += KS_BLOCK_K) {
                const long kend = (k0 + KS_BLOCK_K < m) ? k0 + KS_BLOCK_K : m;

                for (i = i0; i < iend; i++) {
                    double *Crow = C + (size_t)i * (size_t)n;
                    const double *Ai = A + (size_t)i * (size_t)m;

                    /* Diagonal tile: only compute entries with j <= i. */
                    const long jmax = (jend - 1 > i) ? i : jend - 1;

                    for (j = j0; j <= jmax; j++) {
                        const double *Aj = A + (size_t)j * (size_t)m;
                        double sum = 0.0;

                        for (k = k0; k < kend; k++) {
                            sum += Ai[k] * Aj[k];
                        }
                        Crow[j] = beta * Crow[j] + alpha * sum;
                    }
                }
            }
        }
    }
}
