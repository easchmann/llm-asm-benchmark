void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    /* Block size chosen to fit a few tiles in L1 cache (e.g., 32x32 doubles = 8 KiB per tile). */
    const long BLOCK_SIZE = 32;

    for (long i = 0; i < ni; i += BLOCK_SIZE) {
        long i_max = (i + BLOCK_SIZE < ni) ? i + BLOCK_SIZE : ni;
        for (long j = 0; j < nj; j += BLOCK_SIZE) {
            long j_max = (j + BLOCK_SIZE < nj) ? j + BLOCK_SIZE : nj;

            /* Scale the C tile by beta. */
            for (long ii = i; ii < i_max; ++ii) {
                long c_idx = ii * nj + j;
                for (long jj = j; jj < j_max; ++jj) {
                    C[c_idx++] *= beta;
                }
            }

            /* Accumulate A * B into the C tile. */
            for (long k = 0; k < nk; k += BLOCK_SIZE) {
                long k_max = (k + BLOCK_SIZE < nk) ? k + BLOCK_SIZE : nk;
                for (long ii = i; ii < i_max; ++ii) {
                    for (long kk = k; kk < k_max; ++kk) {
                        double a_val = alpha * A[ii * nk + kk];
                        long c_idx = ii * nj + j;
                        long b_idx = kk * nj + j;
                        for (long jj = j; jj < j_max; ++jj) {
                            C[c_idx++] += a_val * B[b_idx++];
                        }
                    }
                }
            }
        }
    }
}
