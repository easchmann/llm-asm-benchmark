void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /*
     * Compute: D = beta * D + alpha * (A * B) * C
     *
     * A is ni x nk (row-major, so A[i*nk + k])
     * B is nk x nj (row-major, so B[k*nj + j])
     * C is nj x nl (row-major, so C[j*nl + l])
     * D is ni x nl (row-major, so D[i*nl + l])
     * tmp is ni x nj (row-major, so tmp[i*nj + j])
     *
     * Step 1: tmp = A * B  (ni x nj)
     * Step 2: D = beta * D + alpha * (tmp * C)  (ni x nl)
     */

    long i, j, k, l;

    /* Step 1: Compute tmp = A * B */
    /* tmp[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j] */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            double sum = 0.0;
            for (k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = sum;
        }
    }

    /* Step 2: D = beta * D + alpha * (tmp * C) */
    /* tmp is ni x nj, C is nj x nl */
    /* (tmp * C)[i][l] = sum_{j=0}^{nj-1} tmp[i][j] * C[j][l] */
    for (i = 0; i < ni; i++) {
        for (l = 0; l < nl; l++) {
            double sum = 0.0;
            for (j = 0; j < nj; j++) {
                sum += tmp[i * nj + j] * C[j * nl + l];
            }
            D[i * nl + l] = beta * D[i * nl + l] + alpha * sum;
        }
    }
}
