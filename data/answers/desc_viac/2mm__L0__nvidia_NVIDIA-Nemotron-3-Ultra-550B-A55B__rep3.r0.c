void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    long i, j, k;

    /* Phase 1: tmp = alpha * A * B  (tmp is ni x nj) */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            tmp[i * nj + j] = 0.0;
        }
    }
    for (i = 0; i < ni; i++) {
        for (k = 0; k < nk; k++) {
            double a = alpha * A[i * nk + k];
            for (j = 0; j < nj; j++) {
                tmp[i * nj + j] += a * B[k * nj + j];
            }
        }
    }

    /* Phase 2: D = beta * D + tmp * C  (D is ni x nl) */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nl; j++) {
            D[i * nl + j] *= beta;
        }
    }
    for (i = 0; i < ni; i++) {
        for (k = 0; k < nj; k++) {
            double t = tmp[i * nj + k];
            for (j = 0; j < nl; j++) {
                D[i * nl + j] += t * C[k * nl + j];
            }
        }
    }
}
