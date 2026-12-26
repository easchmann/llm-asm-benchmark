void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C, double *D)
{
    long i, j, k, l;

    /* tmp = alpha * A * B */
    for (i = 0; i < ni; ++i) {
        for (j = 0; j < nj; ++j) {
            tmp[i * nj + j] = 0.0;
        }
    }

    for (i = 0; i < ni; ++i) {
        for (k = 0; k < nk; ++k) {
            double a = A[i * nk + k];
            for (j = 0; j < nj; ++j) {
                tmp[i * nj + j] += a * B[k * nj + j];
            }
        }
    }

    if (alpha != 1.0) {
        for (i = 0; i < ni; ++i) {
            for (j = 0; j < nj; ++j) {
                tmp[i * nj + j] *= alpha;
            }
        }
    }

    /* D = beta * D + tmp * C */
    for (i = 0; i < ni; ++i) {
        for (l = 0; l < nl; ++l) {
            double sum = 0.0;
            for (k = 0; k < nj; ++k) {
                sum += tmp[i * nj + k] * C[k * nl + l];
            }
            D[i * nl + l] = beta * D[i * nl + l] + sum;
        }
    }
}
