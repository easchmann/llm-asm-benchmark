void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    double *restrict c = C;
    const double *restrict a = A;
    const double *restrict b = B;

    /* First compute C = beta * C. */
    if (beta == 0.0) {
        for (long i = 0; i < ni; ++i) {
            double *const row = c + i * nj;
            for (long j = 0; j < nj; ++j) {
                row[j] = 0.0;
            }
        }
    } else if (beta != 1.0) {
        for (long i = 0; i < ni; ++i) {
            double *const row = c + i * nj;
            for (long j = 0; j < nj; ++j) {
                row[j] *= beta;
            }
        }
    }

    if (alpha == 0.0) {
        return;
    }

    /* Cache-sized blocks; dimensions may be arbitrary. */
    enum { TILE_I = 64, TILE_J = 256, TILE_K = 64 };

    for (long jj = 0; jj < nj; ) {
        long jn = nj - jj;
        if (jn > TILE_J) {
            jn = TILE_J;
        }
        const long jend = jj + jn;

        for (long kk = 0; kk < nk; ) {
            long kn = nk - kk;
            if (kn > TILE_K) {
                kn = TILE_K;
            }
            const long kend = kk + kn;

            for (long ii = 0; ii < ni; ) {
                long in = ni - ii;
                if (in > TILE_I) {
                    in = TILE_I;
                }
                const long iend = ii + in;

                long i = ii;

                /* Process four rows at a time so each loaded B value is reused. */
                while (iend - i >= 4) {
                    const double *restrict a0 = a + i * nk;
                    const double *restrict a1 = a0 + nk;
                    const double *restrict a2 = a1 + nk;
                    const double *restrict a3 = a2 + nk;

                    double *restrict c0 = c + i * nj;
                    double *restrict c1 = c0 + nj;
                    double *restrict c2 = c1 + nj;
                    double *restrict c3 = c2 + nj;

                    for (long k = kk; k < kend; ++k) {
                        const double *restrict brow = b + k * nj;
                        const double av0 = alpha * a0[k];
                        const double av1 = alpha * a1[k];
                        const double av2 = alpha * a2[k];
                        const double av3 = alpha * a3[k];

                        for (long j = jj; j < jend; ++j) {
                            const double bv = brow[j];
                            c0[j] += av0 * bv;
                            c1[j] += av1 * bv;
                            c2[j] += av2 * bv;
                            c3[j] += av3 * bv;
                        }
                    }

                    i += 4;
                }

                /* Handle remaining rows. */
                for (; i < iend; ++i) {
                    const double *restrict arow = a + i * nk;
                    double *restrict crow = c + i * nj;

                    for (long k = kk; k < kend; ++k) {
                        const double *restrict brow = b + k * nj;
                        const double av = alpha * arow[k];

                        for (long j = jj; j < jend; ++j) {
                            crow[j] += av * brow[j];
                        }
                    }
                }

                ii = iend;
            }

            kk = kend;
        }

        jj = jend;
    }
}
