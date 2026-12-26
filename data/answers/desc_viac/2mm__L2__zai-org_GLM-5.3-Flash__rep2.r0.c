#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /* Step 1: tmp = alpha * A * B   (tmp is ni x nj) */
    long i, j, k;
    for (i = 0; i < ni; i++) {
        const double *Ai = A + i * nk;
        double *Ti = tmp + i * nj;
        /* zero the row first */
        for (j = 0; j < nj; j++)
            Ti[j] = 0.0;
        for (k = 0; k < nk; k++) {
            double a = Ai[k] * alpha;
            if (a != 0.0) {
                const double *Bk = B + k * nj;
                for (j = 0; j < nj; j++)
                    Ti[j] += a * Bk[j];
            }
        }
    }

    /* Step 2: D = beta * D + tmp * C   (D is ni x nl) */
    for (i = 0; i < ni; i++) {
        const double *Ti = tmp + i * nj;
        double *Di = D + i * nl;
        for (j = 0; j < nl; j++) {
            double s = 0.0;
            for (k = 0; k < nj; k++)
                s += Ti[k] * C[k * nl + j];
            Di[j] = beta * Di[j] + s;
        }
    }
}
