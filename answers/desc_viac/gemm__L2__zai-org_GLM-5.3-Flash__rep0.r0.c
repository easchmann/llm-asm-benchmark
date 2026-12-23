/* gemm.c
 *
 * C = alpha * A * B + beta * C
 *
 * A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
 * C is updated in place from its initial contents.
 *
 * Plain C11, no main, no intrinsics.
 */

#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* The caller guarantees the arrays do not overlap, so restrict is valid
     * and lets the compiler vectorize the inner loop. */
    double *restrict Cp = C;
    const double *restrict Ap = A;
    const double *restrict Bp = B;

    /* Trivial alpha == 0 case: no product is formed at all. */
    if (alpha == 0.0) {
        if (beta == 0.0) {
            for (long i = 0; i < ni; i++) {
                double *restrict c = Cp + (size_t)i * (size_t)nj;
                for (long j = 0; j < nj; j++)
                    c[j] = 0.0;
            }
        } else {
            for (long i = 0; i < ni; i++) {
                double *restrict c = Cp + (size_t)i * (size_t)nj;
                for (long j = 0; j < nj; j++)
                    c[j] *= beta;
            }
        }
        return;
    }

    /* Fold beta into C up front (or zero C when beta == 0, so that stale,
     * possibly non-finite initial contents do not pollute the result). */
    if (beta == 0.0) {
        for (long i = 0; i < ni; i++) {
            double *restrict c = Cp + (size_t)i * (size_t)nj;
            for (long j = 0; j < nj; j++)
                c[j] = 0.0;
        }
    } else {
        for (long i = 0; i < ni; i++) {
            double *restrict c = Cp + (size_t)i * (size_t)nj;
            for (long j = 0; j < nj; j++)
                c[j] *= beta;
        }
    }

    /* Rank-k update ordering (i, k, j): the innermost loop streams over
     * contiguous rows of B and updates a contiguous row of C, which gives
     * good cache behavior and auto-vectorizes cleanly. */
    for (long i = 0; i < ni; i++) {
        double *restrict c = Cp + (size_t)i * (size_t)nj;
        const double *restrict a = Ap + (size_t)i * (size_t)nk;

        for (long k = 0; k < nk; k++) {
            const double aik = alpha * a[k];
            const double *restrict b = Bp + (size_t)k * (size_t)nj;

            for (long j = 0; j < nj; j++)
                c[j] += aik * b[j];
        }
    }
}
