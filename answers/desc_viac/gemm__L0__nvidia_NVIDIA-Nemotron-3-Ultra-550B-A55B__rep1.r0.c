void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    /* Scale C by beta */
    for (long i = 0; i < ni; ++i) {
        long c_row = i * nj;
        for (long j = 0; j < nj; ++j) {
            C[c_row + j] *= beta;
        }
    }

    /* Blocking parameters tuned for typical L1/L2 cache sizes */
    const long BI = 64;
    const long BJ = 64;
    const long BK = 32;

    /* Blocked matrix multiplication: C += alpha * A * B */
    for (long ii = 0; ii < ni; ii += BI) {
        long i_end = ii + BI < ni ? ii + BI : ni;
        for (long jj = 0; jj < nj; jj += BJ) {
            long j_end = jj + BJ < nj ? jj + BJ : nj;
            for (long kk = 0; kk < nk; kk += BK) {
                long k_end = kk + BK < nk ? kk + BK : nk;

                for (long i = ii; i < i_end; ++i) {
                    long a_row = i * nk;
                    long c_row = i * nj;
                    for (long k = kk; k < k_end; ++k) {
                        double a_ik = alpha * A[a_row + k];
                        long b_row = k * nj;

#pragma GCC unroll 4
                        for (long j = jj; j < j_end; ++j) {
                            C[c_row + j] += a_ik * B[b_row + j];
                        }
                    }
                }
            }
        }
    }
}
