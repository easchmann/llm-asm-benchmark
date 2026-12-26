#include <math.h>

/*
 * C -= ... : C := beta*C + alpha*A*B
 * A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
 */
void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    long i, j, k;

    /* Scale C by beta. */
    for (i = 0; i < ni; i++) {
        double *Crow = C + i * nj;
        if (beta == 0.0) {
            for (j = 0; j < nj; j++)
                Crow[j] = 0.0;
        } else {
            for (j = 0; j < nj; j++)
                Crow[j] *= beta;
        }
    }

    if (alpha == 0.0)
        return;

    /* rank-1 updates over k: for each k, add alpha * A(:,k) * B(k,:) to C.
     * The j loop is contiguous in both C and B rows (good cache use and
     * auto-vectorizable); the k loop avoids strided B access entirely. */
    for (i = 0; i < ni; i++) {
        double *Crow = C + i * nj;
        const double *Arow = A + i * nk;
        for (k = 0; k < nk; k++) {
            const double a = alpha * Arow[k];
            if (a == 0.0)
                continue;          /* harmless: no NaN/Inf assumed in B here */
            const double *Brow = B + k * nj;
            for (j = 0; j < nj; j++)
                Crow[j] += a * Brow[j];
        }
    }
}
