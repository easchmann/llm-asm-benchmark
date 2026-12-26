/*
 * gemm: C = alpha * A * B + beta * C
 *
 * A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
 *
 * Cache-blocked with a 4-row micro-kernel; plain C11, no SIMD intrinsics.
 */

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    double *restrict c = C;
    const double *restrict a = A;
    const double *restrict b = B;

    /* Scale C by beta. */
    if (beta == 0.0) {
        for (long i = 0; i < ni; ++i) {
            double *restrict crow = c + i * nj;
            for (long j = 0; j < nj; ++j)
                crow[j] = 0.0;
        }
    } else if (beta != 1.0) {
        for (long i = 0; i < ni; ++i) {
            double *restrict crow = c + i * nj;
            for (long j = 0; j < nj; ++j)
                crow[j] *= beta;
        }
    }

    if (alpha == 0.0)
        return;

    /* Cache block sizes (elements). */
    const long BI = 32;   /* rows of C/A per block   */
    const long BJ = 64;   /* columns of C/B per block */
    const long BK = 128;  /* depth per block          */

    for (long ii = 0; ii < ni; ii += BI) {
        const long imax = (ii + BI < ni) ? ii + BI : ni;

        for (long jj = 0; jj < nj; jj += BJ) {
            const long jmax = (jj + BJ < nj) ? jj + BJ : nj;

            for (long kk = 0; kk < nk; kk += BK) {
                const long kmax = (kk + BK < nk) ? kk + BK : nk;

                long i = ii;

                /* 4-row micro-kernel: reuses each loaded B row for 4 C rows. */
                for (; i + 4 <= imax; i += 4) {
                    double *restrict c0 = c + (i + 0) * nj;
                    double *restrict c1 = c + (i + 1) * nj;
                    double *restrict c2 = c + (i + 2) * nj;
                    double *restrict c3 = c + (i + 3) * nj;
                    const double *restrict a0 = a + (i + 0) * nk;
                    const double *restrict a1 = a + (i + 1) * nk;
                    const double *restrict a2 = a + (i + 2) * nk;
                    const double *restrict a3 = a + (i + 3) * nk;

                    for (long k = kk; k < kmax; ++k) {
                        const double a0v = alpha * a0[k];
                        const double a1v = alpha * a1[k];
                        const double a2v = alpha * a2[k];
                        const double a3v = alpha * a3[k];
                        const double *restrict brow = b + k * nj;

                        for (long j = jj; j < jmax; ++j) {
                            const double bv = brow[j];
                            c0[j] += a0v * bv;
                            c1[j] += a1v * bv;
                            c2[j] += a2v * bv;
                            c3[j] += a3v * bv;
                        }
                    }
                }

                /* Remaining rows. */
                for (; i < imax; ++i) {
                    double *restrict crow = c + i * nj;
                    const double *restrict arow = a + i * nk;

                    for (long k = kk; k < kmax; ++k) {
                        const double av = alpha * arow[k];
                        const double *restrict brow = b + k * nj;

                        for (long j = jj; j < jmax; ++j)
                            crow[j] += av * brow[j];
                    }
                }
            }
        }
    }
}
