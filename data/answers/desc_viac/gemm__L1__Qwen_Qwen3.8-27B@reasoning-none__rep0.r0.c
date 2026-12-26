void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; i++) {
        /* Scale row i of C by beta */
        for (long j = 0; j < nj; j++) {
            C[i * nj + j] *= beta;
        }

        /* Add alpha * A[i,k] * B[k,j] for each k */
        for (long k = 0; k < nk; k++) {
            double a_ik = A[i * nk + k];
            if (a_ik == 0.0) continue;
            double term = alpha * a_ik;
            for (long j = 0; j < nj; j++) {
                C[i * nj + j] += term * B[k * nj + j];
            }
        }
    }
}
