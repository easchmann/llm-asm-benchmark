void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    long i, j, k;

    /* Scale the initial C, avoiding a read when beta is zero. */
    if (beta == 0.0) {
        for (i = 0; i < ni; ++i) {
            double *c_row = C + i * nj;
            for (j = 0; j < nj; ++j)
                c_row[j] = 0.0;
        }
    } else if (beta != 1.0) {
        for (i = 0; i < ni; ++i) {
            double *c_row = C + i * nj;
            for (j = 0; j < nj; ++j)
                c_row[j] *= beta;
        }
    }

    if (alpha == 0.0)
        return;

    /* Row-major i-k-j traversal keeps the innermost accesses contiguous. */
    for (i = 0; i < ni; ++i) {
        double *c_row = C + i * nj;
        const double *a_row = A + i * nk;

        for (k = 0; k < nk; ++k) {
            const double alpha_aik = alpha * a_row[k];
            const double *b_row = B + k * nj;

            for (j = 0; j < nj; ++j)
                c_row[j] += alpha_aik * b_row[j];
        }
    }
}
