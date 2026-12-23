#include <math.h>

/*
 * mm2 computes:
 *   tmp = alpha * A * B              (A: ni x nk, B: nk x nj)
 *   D   = beta * D + tmp * C         (C: nj x nl, D: ni x nl)
 * All matrices are stored row-major, tmp is ni x nj scratch space.
 */
void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    long i, j, k;

    /* tmp[i][j] = alpha * sum_k A[i][k] * B[k][j] */
    for (i = 0; i < ni; i++) {
        const double *Ai = A + (size_t)i * (size_t)nk;
        double *Ti = tmp + (size_t)i * (size_t)nj;

        /* Initialize row of tmp with alpha * A[i][k] * B[k][:] accumulation. */
        for (j = 0; j < nj; j++)
            Ti[j] = 0.0;

        for (k = 0; k < nk; k++) {
            const double a = alpha * Ai[k];
            if (a != 0.0) {
                const double *Bk = B + (size_t)k * (size_t)nj;
                for (j = 0; j < nj; j++)
                    Ti[j] += a * Bk[j];
            }
        }
    }

    /* Handle beta == 0 specially: D = tmp * C (0 * possibly-inf/NaN avoided). */
    if (beta == 0.0) {
        for (i = 0; i < ni; i++) {
            const double *Ti = tmp + (size_t)i * (size_t)nj;
            double *Di = D + (size_t)i * (size_t)nl;

            for (j = 0; j < nl; j++)
                Di[j] = 0.0;

            for (k = 0; k < nj; k++) {
                const double t = Ti[k];
                if (t != 0.0) {
                    const double *Ck = C + (size_t)k * (size_t)nl;
                    for (j = 0; j < nl; j++)
                        Di[j] += t * Ck[j];
                }
            }
        }
    } else {
        for (i = 0; i < ni; i++) {
            const double *Ti = tmp + (size_t)i * (size_t)nj;
            double *Di = D + (size_t)i * (size_t)nl;

            for (j = 0; j < nl; j++)
                Di[j] = beta * Di[j];

            for (k = 0; k < nj; k++) {
                const double t = Ti[k];
                if (t != 0.0) {
                    const double *Ck = C + (size_t)k * (size_t)nl;
                    for (j = 0; j < nl; j++)
                        Di[j] += t * Ck[j];
                }
            }
        }
    }
}
