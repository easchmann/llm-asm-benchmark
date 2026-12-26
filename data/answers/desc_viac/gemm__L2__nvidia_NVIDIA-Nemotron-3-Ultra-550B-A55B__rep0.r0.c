void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    /* Block sizes chosen to fit L1 cache (typically 32–64 KiB per core):
     *   A block: BI * BK * 8  bytes
     *   B block: BK * BJ * 8  bytes
     *   C block: BI * BJ * 8  bytes
     * With BI=64, BJ=64, BK=16: ~48 KiB total. */
    const long BI = 64;
    const long BJ = 64;
    const long BK = 16;

    /* Quick path: alpha == 0 -> C = beta * C */
    if (alpha == 0.0) {
        if (beta == 1.0) return;
        if (beta == 0.0) {
            for (long i = 0; i < ni; ++i)
                for (long j = 0; j < nj; ++j)
                    C[i * nj + j] = 0.0;
            return;
        }
        for (long i = 0; i < ni; ++i)
            for (long j = 0; j < nj; ++j)
                C[i * nj + j] *= beta;
        return;
    }

    /* Blocked matrix multiplication: C = alpha*A*B + beta*C */
    for (long i_block = 0; i_block < ni; i_block += BI) {
        long i_limit = i_block + BI;
        if (i_limit > ni) i_limit = ni;

        for (long j_block = 0; j_block < nj; j_block += BJ) {
            long j_limit = j_block + BJ;
            if (j_limit > nj) j_limit = nj;

            /* Apply beta to the current C tile */
            if (beta == 0.0) {
                for (long i = i_block; i < i_limit; ++i)
                    for (long j = j_block; j < j_limit; ++j)
                        C[i * nj + j] = 0.0;
            } else if (beta != 1.0) {
                for (long i = i_block; i < i_limit; ++i)
                    for (long j = j_block; j < j_limit; ++j)
                        C[i * nj + j] *= beta;
            }

            /* Accumulate A * B into C tile */
            for (long k_block = 0; k_block < nk; k_block += BK) {
                long k_limit = k_block + BK;
                if (k_limit > nk) k_limit = nk;

                for (long i = i_block; i < i_limit; ++i) {
                    for (long k = k_block; k < k_limit; ++k) {
                        double a = alpha * A[i * nk + k];
                        long j = j_block;
                        /* Unroll inner loop by 4 for better ILP and reduced overhead */
                        for (; j + 3 < j_limit; j += 4) {
                            C[i * nj + j]     += a * B[k * nj + j];
                            C[i * nj + j + 1] += a * B[k * nj + j + 1];
                            C[i * nj + j + 2] += a * B[k * nj + j + 2];
                            C[i * nj + j + 3] += a * B[k * nj + j + 3];
                        }
                        for (; j < j_limit; ++j) {
                            C[i * nj + j] += a * B[k * nj + j];
                        }
                    }
                }
            }
        }
    }
}
