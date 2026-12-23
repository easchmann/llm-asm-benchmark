void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D) {
    /* First computation: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j] */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            double sum = 0.0;
            for (long k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = alpha * sum;
        }
    }

    /* Second computation: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j] */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nl; j++) {
            double sum = 0.0;
            for (long k = 0; k < nj; k++) {
                sum += tmp[i * nj + k] * C[k * nl + j];
            }
            D[i * nl + j] = beta * D[i * nl + j] + sum;
        }
    }
}
