#include <math.h>

/*
 * C := beta*C + alpha * A * B
 *
 * A: ni x nk (row-major), B: nk x nj (row-major), C: ni x nj (row-major).
 * C is read and written in place; no aliasing between A, B, C.
 *
 * Implementation notes:
 * - The update is reordered into an i,k,j loop so that the innermost loop
 *   streams over contiguous memory (both C and B rows), which gcc can
 *   auto-vectorize.
 * - The i and j loops are blocked so that a tile of C stays in cache
 *   while a block of B is reused across several rows of A.
 * - Scaling the C tile by beta first (before accumulation) is
 *   element-wise equivalent to the reference order.
 */
void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* Block sizes chosen for typical L1/L2 cache sizes on x86-64. */
    const long BI = 48;   /* rows of A / C per block */
    const long BJ = 256;  /* columns of B / C per block */

    for (long i0 = 0; i0 < ni; i0 += BI) {
        const long iend = (i0 + BI < ni) ? i0 + BI : ni;

        for (long j0 = 0; j0 < nj; j0 += BJ) {
            const long jend = (j0 + BJ < nj) ? j0 + BJ : nj;
            const long jb = jend - j0;

            /* Scale the C tile by beta. */
            for (long i = i0; i < iend; i++) {
                double *crow = C + i * nj + j0;
                for (long j = 0; j < jb; j++)
                    crow[j] *= beta;
            }

            /* Accumulate alpha * A * B into the C tile. */
            for (long k = 0; k < nk; k++) {
                const double *brow = B + k * nj + j0;

                for (long i = i0; i < iend; i++) {
                    const double a = alpha * A[i * nk + k];
                    double *crow = C + i * nj + j0;

                    for (long j = 0; j < jb; j++)
                        crow[j] += a * brow[j];
                }
            }
        }
    }
}
