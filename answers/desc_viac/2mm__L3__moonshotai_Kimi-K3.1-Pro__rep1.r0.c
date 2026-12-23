void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    long i, j, k;

    for (i = 0; i < ni; ++i) {
        for (j = 0; j < nj; ++j) {
            tmp[i * nj + j] = 0.0;
            for (k = 0; k < nk; ++k) {
                tmp[i * nj + j] +=
                    alpha * A[i * nk + k] * B[k * nj + j];
            }
        }
    }

    for (i = 0; i < ni; ++i) {
        for (j = 0; j < nl; ++j) {
            D[i * nl + j] *= beta;
            for (k = 0; k < nj; ++k) {
                D[i * nl + j] +=
                    tmp[i * nj + k] * C[k * nl + j];
            }
        }
    }
}
