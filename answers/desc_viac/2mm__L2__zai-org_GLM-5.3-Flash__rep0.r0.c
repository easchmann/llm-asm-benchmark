#include <math.h>

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    long i, j, k, l;

    /* tmp = alpha * A * B  (ni x nj) */
    for (i = 0; i < ni; i++) {
        const double *Ai = A + i * nk;
        double *Ti = tmp + i * nj;

        /* initialize row i of tmp with alpha * A(i,0) * row 0 of B */
        const double a0 = Ai[0];
        if (a0 != 0.0) {
            const double *B0 = B;
            for (j = 0; j < nj; j++) {
                Ti[j] = a0 * B0[j] * alpha;
            }
        } else {
            for (j = 0; j < nj; j++) {
                Ti[j] = 0.0;
            }
        }

        /* accumulate remaining terms */
        for (k = 1; k < nk; k++) {
            const double aik = Ai[k];
            if (aik == 0.0)
                continue;
            const double *Bk = B + k * nj;
            for (j = 0; j < nj; j++) {
                Ti[j] += aik * Bk[j] * alpha;
            }
        }
    }

    /* D = tmp * C + beta * D  (tmp is ni x nj, C is nj x nl, D is ni x nl) */
    for (i = 0; i < ni; i++) {
        const double *Ti = tmp + i * nj;
        double *Di = D + i * nl;

        /* start with beta * existing D row */
        if (beta != 1.0) {
            if (beta == 0.0) {
                for (l = 0; l < nl; l++) {
                    Di[l] = 0.0;
                }
            } else {
                for (l = 0; l < nl; l++) {
                    Di[l] *= beta;
                }
            }
        }

        /* accumulate tmp(row i) * C columns */
        for (j = 0; j < nj; j++) {
            const double tij = Ti[j];
            if (tij == 0.0)
                continue;
            const double *Cj = C + j * nl;
            for (l = 0; l < nl; l++) {
                Di[l] += tij * Cj[l];
            }
        }
    }
}
