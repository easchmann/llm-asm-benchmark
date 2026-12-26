/* gemm.c
 *
 * Computes C = alpha * A * B + beta * C, where
 *   A is an ni x nk matrix (row-major),
 *   B is an nk x nj matrix (row-major),
 *   C is an ni x nj matrix (row-major), both input and output.
 *
 * Plain C11, no SIMD intrinsics, no inline assembly.
 */

/*#include <math.h>  -- not needed, kept out to satisfy "include only if needed" */

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /*
     * Step 1: scale the existing C by beta.
     * Following BLAS convention, beta == 0 means C's old contents
     * (even non-finite values) are ignored.
     */
    if (beta == 0.0) {
        for (long i = 0; i < ni; i++) {
            double *Crow = C + i * nj;
            for (long j = 0; j < nj; j++) {
                Crow[j] = 0.0;
            }
        }
    } else if (beta != 1.0) {
        for (long i = 0; i < ni; i++) {
            double *Crow = C + i * nj;
            for (long j = 0; j < nj; j++) {
                Crow[j] *= beta;
            }
        }
    } else {
        /* beta == 1.0: C keeps its current values, nothing to do. */
    }

    /*
     * Step 2: accumulate alpha * A * B into C.
     *
     * Loop order i, k, j gives unit-stride access to the current row of B
     * and a small k-block keeps the working slice of the C row hot in the
     * innermost loops, which is friendly to the cache even for large nj/nk.
     * All offsets are computed with long arithmetic; matrices are arbitrary
     * runtime sizes.
     */
    const long KB = 64;  /* k block size: 64 doubles of a C row = 512 bytes */
    const long JB = 256; /* j block size: keeps a B row's active slice small */

    for (long i = 0; i < ni; i++) {
        double *Crow = C + i * nj;
        const double *Arow = A + i * nk;

        for (long jb = 0; jb < nj; jb += JB) {
            const long jend = (jb + JB < nj) ? (jb + JB) : nj;

            for (long k = 0; k < nk; k++) {
                const double a = alpha * Arow[k];
                const double *Brow = B + k * nj;

                for (long j = jb; j < jend; j++) {
                    Crow[j] += a * Brow[j];
                }
            }
        }
    }
}
