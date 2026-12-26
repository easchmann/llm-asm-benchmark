#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    long i, j, k;

    /* Scale C by beta first, handling the common special cases cheaply. */
    if (beta == 0.0) {
        for (i = 0; i < ni; i++)
            for (j = 0; j < nj; j++)
                C[i * nj + j] = 0.0;
    } else if (beta != 1.0) {
        for (i = 0; i < ni; i++)
            for (j = 0; j < nj; j++)
                C[i * nj + j] *= beta;
    }

    if (alpha == 0.0)
        return;

    /* Blocked ikj-loop GEMM: the innermost loop walks contiguously over
       a row of both B and C, which gives good spatial locality, and the
       accumulator is kept in a register across the k-loop. */
    {
        /* Cache-block size: a few KB per panel fits comfortably in L1. */
        const long BS = 64;
        long i0, j0, k0;

        for (i0 = 0; i0 < ni; i0 += BS) {
            long iend = i0 + BS;
            if (iend > ni) iend = ni;

            for (k0 = 0; k0 < nk; k0 += BS) {
                long kend = k0 + BS;
                if (kend > nk) kend = nk;

                for (j0 = 0; j0 < nj; j0 += BS) {
                    long jend = j0 + BS;
                    if (jend > nj) jend = nj;

                    for (i = i0; i < iend; i++) {
                        const double *Arow = A + i * nk;
                        double *Crow = C + i * nj;

                        for (j = j0; j < jend; j++) {
                            double acc = 0.0;
                            for (k = k0; k < kend; k++) {
                                acc += Arow[k] * B[k * nj + j];
                            }
                            Crow[j] += alpha * acc;
                        }
                    }
                }
            }
        }
    }
}
