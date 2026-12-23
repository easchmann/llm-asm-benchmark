void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C, double *D)
{
    // Step 1: tmp = alpha * A * B
    for (long i = 0; i < ni; ++i) {
        // Initialize row i of tmp to zero
        for (long j = 0; j < nj; ++j) {
            tmp[i * nj + j] = 0.0;
        }
        // Multiply A[i,:] by B[:,:]
        for (long k = 0; k < nk; ++k) {
            double a = alpha * A[i * nk + k];
            for (long j = 0; j < nj; ++j) {
                tmp[i * nj + j] += a * B[k * nj + j];
            }
        }
    }

    // Step 2: D = beta * D + tmp * C
    for (long i = 0; i < ni; ++i) {
        // Scale D by beta
        for (long j = 0; j < nl; ++j) {
            D[i * nl + j] *= beta;
        }
        // Add tmp[i,:] * C[:,:]
        for (long k = 0; k < nj; ++k) {
            double t = tmp[i * nj + k];
            for (long j = 0; j < nl; ++j) {
                D[i * nl + j] += t * C[k * nl + j];
            }
        }
    }
}
