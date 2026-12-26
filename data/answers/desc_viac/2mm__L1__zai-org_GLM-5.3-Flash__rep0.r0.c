#include <stddef.h>

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    long cc = 4096 / sizeof(double); /* tiling block size in elements */

    /* tmp(i,j) = alpha * sum_k A(i,k) * B(k,j) */
    for (long jj = 0; jj < nj; jj += cc) {
        long jend = (jj + cc < nj) ? (jj + cc) : nj;
        for (long i = 0; i < ni; i++) {
            for (long j = jj; j < jend; j++) {
                tmp[i * nj + j] = 0.0;
            }
            for (long k = 0; k < nk; k++) {
                const double a = A[i * nk + k];
                if (a == 0.0) continue;
                const double *Brow = B + k * nj;
                for (long j = jj; j < jend; j++) {
                    tmp[i * nj + j] += a * Brow[j];
                }
            }
        }
    }
    if (alpha != 1.0) {
        for (long i = 0; i < ni; i++) {
            for (long j = 0; j < nj; j++) {
                tmp[i * nj + j] *= alpha;
            }
        }
    }

    /* D(i,l) = beta * D(i,l) + sum_j tmp(i,j) * C(j,l) */
    for (long jj = 0; jj < nl; jj += cc) {
        long jend = (jj + cc < nl) ? (jj + cc) : nl;
        for (long i = 0; i < ni; i++) {
            double *Drow = D + i * nl;
            const double *Trow = tmp + i * nj;
            if (beta == 0.0) {
                for (long j = jj; j < jend; j++) {
                    Drow[j] = 0.0;
                }
            } else if (beta != 1.0) {
                for (long j = jj; j < jend; j++) {
                    Drow[j] *= beta;
                }
            }
            for (long k = 0; k < nj; k++) {
                const double a = Trow[k];
                if (a == 0.0) continue;
                const double *Crow = C + k * nl;
                for (long j = jj; j < jend; j++) {
                    Drow[j] += a * Crow[j];
                }
            }
        }
    }
}
