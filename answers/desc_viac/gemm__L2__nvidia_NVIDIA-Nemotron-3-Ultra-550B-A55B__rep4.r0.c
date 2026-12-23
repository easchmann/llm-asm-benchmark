void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    // Cache blocking parameters (tuned for typical L1/L2 cache sizes)
    const long BM = 64;
    const long BN = 64;
    const long BK = 64;

    // Apply beta scaling to C: C = beta * C
    if (beta == 0.0) {
        for (long i = 0; i < ni; ++i) {
            for (long j = 0; j < nj; ++j) {
                C[i * nj + j] = 0.0;
            }
        }
    } else if (beta != 1.0) {
        for (long i = 0; i < ni; ++i) {
            for (long j = 0; j < nj; ++j) {
                C[i * nj + j] *= beta;
            }
        }
    }

    // If alpha is zero, no need to compute matrix product
    if (alpha == 0.0) {
        return;
    }

    // Blocked matrix multiplication: C += alpha * A * B
    // Loop order: blocks of I, K, J; inner loops i, k, j
    for (long i_blk = 0; i_blk < ni; i_blk += BM) {
        long i_end = (i_blk + BM < ni) ? i_blk + BM : ni;
        for (long k_blk = 0; k_blk < nk; k_blk += BK) {
            long k_end = (k_blk + BK < nk) ? k_blk + BK : nk;
            for (long j_blk = 0; j_blk < nj; j_blk += BN) {
                long j_end = (j_blk + BN < nj) ? j_blk + BN : nj;

                // Micro-kernel for the current block
                for (long i = i_blk; i < i_end; ++i) {
                    for (long k = k_blk; k < k_end; ++k) {
                        double a = alpha * A[i * nk + k];
                        long j = j_blk;
                        // Unroll inner loop by 4 for better ILP and reduced loop overhead
                        for (; j + 3 < j_end; j += 4) {
                            C[i * nj + j]     += a * B[k * nj + j];
                            C[i * nj + j + 1] += a * B[k * nj + j + 1];
                            C[i * nj + j + 2] += a * B[k * nj + j + 2];
                            C[i * nj + j + 3] += a * B[k * nj + j + 3];
                        }
                        // Remainder loop
                        for (; j < j_end; ++j) {
                            C[i * nj + j] += a * B[k * nj + j];
                        }
                    }
                }
            }
        }
    }
}
