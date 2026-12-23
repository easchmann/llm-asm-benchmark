void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D) {
    /* Step 1: tmp = alpha * A * B
       A is ni x nk (row-major, columns = nk)
       B is nk x nj (row-major, columns = nj)
       tmp is ni x nj (row-major, columns = nj)
    */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            double sum = 0.0;
            for (long k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = alpha * sum;
        }
    }

    /* Step 2: D = beta * D + tmp * C
       tmp is ni x nj (row-major, columns = nj)
       C is nj x nl (row-major, columns = nl)
       D is ni x nl (row-major, columns = nl)
    */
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
