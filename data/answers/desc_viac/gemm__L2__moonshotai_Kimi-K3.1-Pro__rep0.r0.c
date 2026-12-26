void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* Scale the initial C, avoiding unnecessary work for common beta values. */
    if (beta == 0.0) {
        for (long i = 0; i < ni; ++i) {
            double *c_row = C + i * nj;
            for (long j = 0; j < nj; ++j)
                c_row[j] = 0.0;
        }
    } else if (beta != 1.0) {
        for (long i = 0; i < ni; ++i) {
            double *c_row = C + i * nj;
            for (long j = 0; j < nj; ++j)
                c_row[j] *= beta;
        }
    }

    if (alpha == 0.0)
        return;

    /*
     * Cache-blocked i-k-j multiplication.  The innermost loop accesses
     * contiguous elements of B and C and is suitable for compiler
     * vectorization.
     */
    const long block_i = 64;
    const long block_j = 64;
    const long block_k = 64;

    for (long ii = 0; ii < ni; ii += block_i) {
        const long i_end =
            (ni - ii < block_i) ? ni : ii + block_i;

        for (long kk = 0; kk < nk; kk += block_k) {
            const long k_end =
                (nk - kk < block_k) ? nk : kk + block_k;

            for (long jj = 0; jj < nj; jj += block_j) {
                const long j_end =
                    (nj - jj < block_j) ? nj : jj + block_j;

                for (long i = ii; i < i_end; ++i) {
                    double *restrict c_row = C + i * nj;
                    const double *restrict a_row = A + i * nk;

                    for (long k = kk; k < k_end; ++k) {
                        const double a = alpha * a_row[k];
                        const double *restrict b_row = B + k * nj;

                        for (long j = jj; j < j_end; ++j)
                            c_row[j] += a * b_row[j];
                    }
                }
            }
        }
    }
}
