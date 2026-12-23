void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D) {
    /*
     * Compute D = alpha * A * B * C + beta * D
     * A is ni x nk (row-major)
     * B is nk x nj (row-major)
     * C is nj x nl (row-major)
     * D is ni x nl (row-major), updated in-place
     * tmp is ni x nj (row-major), scratch space
     *
     * Step 1: Compute tmp = alpha * A * B
     *   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
     *
     * Step 2: Compute D = tmp * C + beta * D
     *   D[i][l] = sum_j tmp[i][j] * C[j][l] + beta * D[i][l]
     */

    long i, j, k, l;

    /* Step 1: tmp = alpha * A * B */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            double sum = 0.0;
            for (k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = alpha * sum;
        }
    }

    /* Step 2: D = tmp * C + beta * D */
    for (i = 0; i < ni; i++) {
        for (l = 0; l < nl; l++) {
            double sum = 0.0;
            for (j = 0; j < nj; j++) {
                sum += tmp[i * nj + j] * C[j * nl + l];
            }
            D[i * nl + l] = sum + beta * D[i * nl + l];
        }
    }
}
