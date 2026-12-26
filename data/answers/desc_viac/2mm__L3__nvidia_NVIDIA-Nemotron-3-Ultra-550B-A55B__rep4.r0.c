void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /* tmp = alpha * A * B */
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            tmp[i * nj + j] = 0.0;
        }
    }
    for (long i = 0; i < ni; ++i) {
        for (long k = 0; k < nk; ++k) {
            double a = A[i * nk + k];
            for (long j = 0; j < nj; ++j) {
                tmp[i * nj + j] += alpha * a * B[k * nj + j];
            }
        }
    }

    /* D = beta * D */
    for (long i = 0; i < ni; ++i) {
        for (long l = 0; l < nl; ++l) {
            D[i * nl + l] *= beta;
        }
    }

    /* D += tmp * C */
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            double t = tmp[i * nj + j];
            for (long l = 0; l < nl; ++l) {
                D[i * nl + l] += t * C[j * nl + l];
            }
        }
    }
}
