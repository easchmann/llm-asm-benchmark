void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    long tmp_size = ni * nj;
    long D_size = ni * nl;

    /* Initialize tmp to zero */
    for (long idx = 0; idx < tmp_size; idx++) {
        tmp[idx] = 0.0;
    }

    /* Compute tmp = alpha * A * B */
    for (long i = 0; i < ni; i++) {
        for (long k = 0; k < nk; k++) {
            double a = alpha * A[i * nk + k];
            for (long j = 0; j < nj; j++) {
                tmp[i * nj + j] += a * B[k * nj + j];
            }
        }
    }

    /* Scale D by beta */
    if (beta != 1.0) {
        for (long idx = 0; idx < D_size; idx++) {
            D[idx] *= beta;
        }
    }

    /* Compute D += tmp * C */
    for (long i = 0; i < ni; i++) {
        for (long k = 0; k < nj; k++) {
            double t = tmp[i * nj + k];
            if (t != 0.0) {
                for (long j = 0; j < nl; j++) {
                    D[i * nl + j] += t * C[k * nl + j];
                }
            }
        }
    }
}
