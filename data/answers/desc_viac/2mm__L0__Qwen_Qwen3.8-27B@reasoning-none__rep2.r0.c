void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    long i, j, k;

    /* First loop: tmp = alpha * A * B */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            double sum = 0.0;
            for (k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = alpha * sum;
        }
    }

    /* Second loop: D = beta * D + tmp * C */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nl; j++) {
            double val = beta * D[i * nl + j];
            for (k = 0; k < nj; k++) {
                val += tmp[i * nj + k] * C[k * nl + j];
            }
            D[i * nl + j] = val;
        }
    }
}
