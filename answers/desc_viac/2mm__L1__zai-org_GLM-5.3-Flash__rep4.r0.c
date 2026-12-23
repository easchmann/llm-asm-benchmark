#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    long i, j, k;

    /* tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]   (i-k-j order) */
    for (i = 0; i < ni; i++) {
        const double *Ai = A + i * nk;
        double *Ti = tmp + i * nj;
        for (j = 0; j < nj; j++)
            Ti[j] = 0.0;
        for (k = 0; k < nk; k++) {
            const double aik = Ai[k];
            if (aik != 0.0) {
                const double *Bk = B + k * nj;
                for (j = 0; j < nj; j++) {
                    Ti[j] += aik * Bk[j];
                }
            }
        }
        if (alpha != 1.0) {
            for (j = 0; j < nj; j++) {
                Ti[j] *= alpha;
            }
        }
    }

    /* D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]  (i-k-j order) */
    for (i = 0; i < ni; i++) {
        const double *Ti = tmp + i * nj;
        double *Di = D + i * nl;
        if (beta != 1.0) {
            if (beta == 0.0) {
                for (j = 0; j < nl; j++)
                    Di[j] = 0.0;
            } else {
                for (j = 0; j < nl; j++)
                    Di[j] *= beta;
            }
        }
        for (k = 0; k < nj; k++) {
            const double tik = Ti[k];
            if (tik != 0.0) {
                const double *Ck = C + k * nl;
                for (j = 0; j < nl; j++) {
                    Di[j] += tik * Ck[j];
                }
            }
        }
    }
}
