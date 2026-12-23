#include <math.h>

/* Naive-ish but reasonably cache-friendly GEMM.
 * C(i,j) = beta*C(i,j) + alpha * sum_k A(i,k)*B(k,j)
 * All matrices row-major.
 */

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    /* First scale C by beta (only needed for alpha != 0, but doing it
     * unconditionally keeps semantics simple and handles alpha == 0
     * correctly: C = beta*C). */
    long total = ni * nj;
    for (long idx = 0; idx < total; ++idx) {
        C[idx] = beta * C[idx];
    }

    if (alpha == 0.0) {
        return;
    }

    /* i-k-j loop order: walks B row-major sequentially for each A row,
     * which is much more cache friendly than the textbook i-j-k order. */
    for (long i = 0; i < ni; ++i) {
        const double *Arow = A + i * nk;
        double *Crow = C + i * nj;

        for (long k = 0; k < nk; ++k) {
            const double a = alpha * Arow[k];
            if (a == 0.0) {
                continue;
            }
            const double *Brow = B + k * nj;

            long j = 0;
            /* Slight manual unrolling of the inner j loop to help
             * gcc's auto-vectorizer see the pattern. */
            for (; j + 4 <= nj; j += 4) {
                Crow[j]     += a * Brow[j];
                Crow[j + 1] += a * Brow[j + 1];
                Crow[j + 2] += a * Brow[j + 2];
                Crow[j + 3] += a * Brow[j + 3];
            }
            for (; j < nj; ++j) {
                Crow[j] += a * Brow[j];
            }
        }
    }
}
