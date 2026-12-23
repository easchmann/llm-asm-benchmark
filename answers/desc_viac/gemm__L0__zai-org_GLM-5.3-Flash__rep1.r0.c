#include <math.h>

#define GEMM_KB 256
#define GEMM_JB 512

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; i++) {
        double *Crow = C + i * nj;
        const double *Arow = A + i * nk;

        /* Scale the existing row of C by beta.
         * The compiler will vectorize this loop. */
        for (long j = 0; j < nj; j++)
            Crow[j] *= beta;

        /* Accumulate A*B into C.
         *
         * Loop order is i, k, j so that the innermost loop over j
         * walks contiguous memory in both the C row and the row of B,
         * which lets gcc auto-vectorize the inner loop.
         *
         * Blocking over k and j improves cache reuse for large
         * matrices. Since the k loop still visits k in ascending
         * order for every j, the accumulation order for each C(i,j)
         * is identical to the naive i, j, k reference order, so the
         * floating-point results match it exactly. */
        for (long kk = 0; kk < nk; kk += GEMM_KB) {
            long kend = kk + GEMM_KB;
            if (kend > nk) kend = nk;

            for (long jj = 0; jj < nj; jj += GEMM_JB) {
                long jend = jj + GEMM_JB;
                if (jend > nj) jend = nj;

                for (long k = kk; k < kend; k++) {
                    const double a = alpha * Arow[k];
                    const double *Brow = B + k * nj;

                    for (long j = jj; j < jend; j++)
                        Crow[j] += a * Brow[j];
                }
            }
        }
    }
}
