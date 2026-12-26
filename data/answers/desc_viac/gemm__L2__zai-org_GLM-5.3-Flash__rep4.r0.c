#include <math.h>
#include <stddef.h>

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; i++) {
        double *crow = C + (size_t)i * (size_t)nj;

        if (alpha == 0.0) {
            /* C row = beta * C row */
            if (beta == 0.0) {
                for (long j = 0; j < nj; j++)
                    crow[j] = 0.0;
            } else {
                for (long j = 0; j < nj; j++)
                    crow[j] *= beta;
            }
            continue;
        }

        if (beta == 0.0) {
            /*BLAS-style: beta == 0 means overwrite, unaffected by any
              (possibly Non- numbered) initial values in C */
            for (long j = 0; j < nj; j++)
                crow[j] = 0.0;
        } else {
            for (long j = 0; j < nj; j++)
                crow[j] *= beta;
        }

        const double *arow = A + (size_t)i * (size_t)nk;

        /* ikj loop order: the C row is updated in place, so the inner
           loop is a simple SAXPY over a contiguous B row, which is
           cache friendly and lets gcc vectorize the j loop. */
        for (long k = 0; k < nk; k++) {
            double a = alpha * arow[k];
            if (a == 0.0)
                continue;
            const double *brow = B + (size_t)k * (size_t)nj;
            for (long j = 0; j < nj; j++)
                crow[j] += a * brow[j];
        }
    }
}
