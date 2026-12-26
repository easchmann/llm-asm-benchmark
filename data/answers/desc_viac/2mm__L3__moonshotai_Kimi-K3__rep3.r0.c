void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B,
         const double *C, double *D)
{
    /* tmp = alpha * (A * B) */
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            tmp[i * nj + j] = 0.0;
        }

        for (long k = 0; k < nk; ++k) {
            const double aik = alpha * A[i * nk + k];
            for (long j = 0; j < nj; ++j) {
                tmp[i * nj + j] += aik * B[k * nj + j];
            }
        }
    }

    /* D = (tmp * C) + beta * D */
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nl; ++j) {
            double sum = 0.0;
            for (long k = 0; k < nj; ++k) {
                sum += tmp[i * nj + k] * C[k * nl + j];
            }
            D[i * nl + j] = sum + beta * D[i * nl + j];
        }
    }
}
