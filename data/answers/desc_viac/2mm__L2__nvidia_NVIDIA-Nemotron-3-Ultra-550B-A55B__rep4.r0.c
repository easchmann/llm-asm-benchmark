void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C, double *D)
{
    // Compute tmp = alpha * A * B
    // Initialize tmp to zero
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            tmp[i * nj + j] = 0.0;
        }
    }

    // Multiply A (ni x nk) by B (nk x nj) with scaling by alpha
    for (long i = 0; i < ni; ++i) {
        for (long k = 0; k < nk; ++k) {
            double a_alpha = alpha * A[i * nk + k];
            const double *B_row = B + k * nj;
            double *tmp_row = tmp + i * nj;
            for (long j = 0; j < nj; ++j) {
                tmp_row[j] += a_alpha * B_row[j];
            }
        }
    }

    // Scale D by beta
    for (long i = 0; i < ni; ++i) {
        for (long l = 0; l < nl; ++l) {
            D[i * nl + l] *= beta;
        }
    }

    // Compute D += tmp * C
    // tmp is ni x nj, C is nj x nl
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            double t = tmp[i * nj + j];
            const double *C_row = C + j * nl;
            double *D_row = D + i * nl;
            for (long l = 0; l < nl; ++l) {
                D_row[l] += t * C_row[l];
            }
        }
    }
}
