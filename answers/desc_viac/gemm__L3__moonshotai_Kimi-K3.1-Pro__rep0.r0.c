void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; ++i) {
        double *c_row = C + i * nj;

        if (beta == 0.0) {
            for (long j = 0; j < nj; ++j)
                c_row[j] = 0.0;
        } else if (beta != 1.0) {
            for (long j = 0; j < nj; ++j)
                c_row[j] *= beta;
        }

        if (alpha == 0.0)
            continue;

        const double *a_row = A + i * nk;

        for (long k = 0; k < nk; ++k) {
            const double a = alpha * a_row[k];
            const double *b_row = B + k * nj;

            for (long j = 0; j < nj; ++j)
                c_row[j] += a * b_row[j];
        }
    }
}
