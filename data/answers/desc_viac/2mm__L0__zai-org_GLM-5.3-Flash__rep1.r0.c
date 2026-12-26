#include <stddef.h>

/*
 * Computes:
 *   tmp = alpha * A * B        (ni x nj)
 *   D   = beta * D + tmp * C   (ni x nl)
 */

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    long i, j, k;

    /* First phase: tmp = alpha * A * B.
     * Loop order i-k-j gives sequential access to B rows and a tmp row
     * that stays in cache/registers across the k loop. */
    for (i = 0; i < ni; i++) {
        double *tmprow = tmp + i * nj;
        const double *arow = A + i * nk;

        /* Zero the tmp row. */
        for (j = 0; j < nj; j++)
            tmprow[j] = 0.0;

        /* Accumulate row-wise: for each k, add alpha*A[i][k] * B_row_k. */
        for (k = 0; k < nk; k++) {
            const double a = alpha * arow[k];
            if (a != 0.0) {
                const double *brow = B + k * nj;
                for (j = 0; j < nj; j++)
                    tmprow[j] += a * brow[j];
            }
        }
    }

    /* Second phase: D = beta * D + tmp * C.
     * Loop order i-k-j gives sequential access to C rows and a D row
     * that stays in cache/registers across the k loop. */
    for (i = 0; i < ni; i++) {
        double *drow = D + i * nl;
        const double *tmprow = tmp + i * nj;

        /* Scale the D row by beta first. */
        for (j = 0; j < nl; j++)
            drow[j] *= beta;

        /* Accumulate: for each k, add tmp[i][k] * C_row_k. */
        for (k = 0; k < nj; k++) {
            const double t = tmprow[k];
            if (t != 0.0) {
                const double *crow = C + k * nl;
                for (j = 0; j < nl; j++)
                    drow[j] += t * crow[j];
            }
        }
    }
}
