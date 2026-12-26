#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    long i, j, k, l;

    /* tmp = alpha * (A * B) */
    for (i = 0; i < ni; i++) {
        double *tmp_row = tmp + i * nj;
        const double *A_row = A + i * nk;
        for (j = 0; j < nj; j++) {
            tmp_row[j] = 0.0;
        }
        for (k = 0; k < nk; k++) {
            double a = alpha * A_row[k];
            if (a != 0.0) {
                const double *B_row = B + k * nj;
                for (j = 0; j < nj; j++) {
                    tmp_row[j] += a * B_row[j];
                }
            }
        }
    }

    /* Scale D by beta */
    for (i = 0; i < ni; i++) {
        double *D_row = D + i * nl;
        for (l = 0; l < nl; l++) {
            D_row[l] *= beta;
        }
    }

    /* D += tmp * C */
    for (i = 0; i < ni; i++) {
        const double *tmp_row = tmp + i * nj;
        double *D_row = D + i * nl;
        for (j = 0; j < nj; j++) {
            double t = tmp_row[j];
            if (t != 0.0) {
                const double *C_row = C + j * nl;
                for (l = 0; l < nl; l++) {
                    D_row[l] += t * C_row[l];
                }
            }
        }
    }
}
