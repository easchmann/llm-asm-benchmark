#include <math.h>

/*
 * C = beta * C + alpha * A * B
 *
 * A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
 *
 * This is a reordering of the reference triple loop: for each row i of C we
 * scale the row by beta once, then accumulate the rank-1 update from each k
 * into that same row. Per output element the floating-point operations
 * (scale by beta, then the nk additions in increasing k) happen in exactly
 * the same order as the reference implementation, so results match, while
 * the memory access pattern stays within one row of C and streams B
 * sequentially, which is much friendlier to the cache hierarchy.
 */
void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; i++) {
        double *Crow = C + (size_t)i * (size_t)nj;
        const double *Arow = A + (size_t)i * (size_t)nk;

        /* Scale row i of C by beta. */
        for (long j = 0; j < nj; j++)
            Crow[j] *= beta;

        /* Accumulate alpha * A[i,k] * B[k,:] into row i of C. */
        for (long k = 0; k < nk; k++) {
            const double a = alpha * Arow[k];
            const double *Brow = B + (size_t)k * (size_t)nj;
            for (long j = 0; j < nj; j++)
                Crow[j] += a * Brow[j];
        }
    }
}
