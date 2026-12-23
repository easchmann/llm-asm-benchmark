void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /* tmp = alpha * A * B   (ni x nj) */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            tmp[i * nj + j] = 0.0;
        }
        for (long k = 0; k < nk; k++) {
            double a = alpha * A[i * nk + k];
            for (long j = 0; j < nj; j++) {
                tmp[i * nj + j] += a * B[k * nj + j];
            }
        }
    }

    /* D = tmp * C + beta * D   (ni x nl) */
    for (long i = 0; i < ni; i++) {
        for (long l = 0; l < nl; l++) {
            D[i * nl + l] *= beta;
        }
        for (long j = 0; j < nj; j++) {
            double t = tmp[i * nj + j];
            for (long l = 0; l < nl; l++) {
                D[i * nl + l] += t * C[j * nl + l];
            }
        }
    }
}
