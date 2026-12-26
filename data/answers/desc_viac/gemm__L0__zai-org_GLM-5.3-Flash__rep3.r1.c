#include <math.h>

/*
 * gemm: C = beta*C + alpha * A * B
 *
 * A is ni x nk, B is nk x nj, C is ni x nj, all row-major.
 * C is updated in place starting from its incoming values.
 *
 * The loops are blocked over k and j so that the slices of the B rows that
 * are streamed through the innermost loop stay resident in the cache, and
 * so that the innermost loop over j walks contiguous memory in both B and
 * C, which lets the compiler vectorize it (and use FMA). The additions for
 * each C element happen in the same k order as the reference loop nest, so
 * the result is bitwise identical to the naive implementation.
 */

#define GEMM_KB 256   /* k block size */
#define GEMM_JB 256   /* j block size */

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    for (long kk = 0; kk < nk; kk += GEMM_KB) {
        const long ke = (kk + GEMM_KB < nk) ? (kk + GEMM_KB) : nk;

        for (long jj = 0; jj < nj; jj += GEMM_JB) {
            const long je = (jj + GEMM_JB < nj) ? (jj + GEMM_JB) : nj;
            const long jb = je - jj;   /* width of this j block */

            for (long i = 0; i < ni; i++) {
                double * restrict Crow = C + (unsigned long)i * (unsigned long)nj + jj;
                const double * restrict Arow = A + (unsigned long)i * (unsigned long)nk;

                /* Apply beta exactly once to each element of C: this
                 * happens on the first k block, for each j block. */
                if (kk == 0) {
                    for (long j = 0; j < jb; j++)
                        Crow[j] *= beta;
                }

                for (long k = kk; k < ke; k++) {
                    const double a = alpha * Arow[k];
                    const double * restrict Brow =
                        B + (unsigned long)k * (unsigned long)nj + jj;

                    /* Contiguous load from Brow, contiguous read-modify-write
                     * of Crow; vectorizable by the compiler. */
                    for (long j = 0; j < jb; j++)
                        Crow[j] += a * Brow[j];
                }
            }
        }
    }
}
