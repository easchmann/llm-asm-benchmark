static void gemm_impl(long ni, long nj, long nk,
                      double alpha, double beta,
                      double *restrict C,
                      const double *restrict A,
                      const double *restrict B)
{
    enum { J_TILE = 256 };
    long i = 0;

    /* Process four rows at a time so that each B element is reused. */
    for (; ni - i >= 4; i += 4) {
        double *c0 = C + i * nj;
        double *c1 = c0 + nj;
        double *c2 = c1 + nj;
        double *c3 = c2 + nj;

        const double *a0 = A + i * nk;
        const double *a1 = a0 + nk;
        const double *a2 = a1 + nk;
        const double *a3 = a2 + nk;

        for (long jb = 0; jb < nj; ) {
            long width = nj - jb;
            if (width > J_TILE)
                width = J_TILE;
            const long je = jb + width;

            if (beta != 1.0) {
                for (long j = jb; j < je; ++j) {
                    c0[j] *= beta;
                    c1[j] *= beta;
                    c2[j] *= beta;
                    c3[j] *= beta;
                }
            }

            long k = 0;
            for (; nk - k >= 2; k += 2) {
                const double x00 = alpha * a0[k];
                const double x01 = alpha * a0[k + 1];
                const double x10 = alpha * a1[k];
                const double x11 = alpha * a1[k + 1];
                const double x20 = alpha * a2[k];
                const double x21 = alpha * a2[k + 1];
                const double x30 = alpha * a3[k];
                const double x31 = alpha * a3[k + 1];

                const double *b0 = B + k * nj;
                const double *b1 = b0 + nj;

                for (long j = jb; j < je; ++j) {
                    const double bj0 = b0[j];
                    const double bj1 = b1[j];
                    double t0 = c0[j];
                    double t1 = c1[j];
                    double t2 = c2[j];
                    double t3 = c3[j];

                    t0 += x00 * bj0;
                    t0 += x01 * bj1;
                    t1 += x10 * bj0;
                    t1 += x11 * bj1;
                    t2 += x20 * bj0;
                    t2 += x21 * bj1;
                    t3 += x30 * bj0;
                    t3 += x31 * bj1;

                    c0[j] = t0;
                    c1[j] = t1;
                    c2[j] = t2;
                    c3[j] = t3;
                }
            }

            if (k < nk) {
                const double x0 = alpha * a0[k];
                const double x1 = alpha * a1[k];
                const double x2 = alpha * a2[k];
                const double x3 = alpha * a3[k];
                const double *b = B + k * nj;

                for (long j = jb; j < je; ++j) {
                    const double bj = b[j];
                    c0[j] += x0 * bj;
                    c1[j] += x1 * bj;
                    c2[j] += x2 * bj;
                    c3[j] += x3 * bj;
                }
            }

            jb = je;
        }
    }

    /* Handle the remaining one to three rows. */
    for (; i < ni; ++i) {
        double *c = C + i * nj;
        const double *a = A + i * nk;

        for (long jb = 0; jb < nj; ) {
            long width = nj - jb;
            if (width > J_TILE)
                width = J_TILE;
            const long je = jb + width;

            if (beta != 1.0) {
                for (long j = jb; j < je; ++j)
                    c[j] *= beta;
            }

            long k = 0;
            for (; nk - k >= 2; k += 2) {
                const double x0 = alpha * a[k];
                const double x1 = alpha * a[k + 1];
                const double *b0 = B + k * nj;
                const double *b1 = b0 + nj;

                for (long j = jb; j < je; ++j) {
                    double t = c[j];
                    t += x0 * b0[j];
                    t += x1 * b1[j];
                    c[j] = t;
                }
            }

            if (k < nk) {
                const double x = alpha * a[k];
                const double *b = B + k * nj;

                for (long j = jb; j < je; ++j)
                    c[j] += x * b[j];
            }

            jb = je;
        }
    }
}

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    gemm_impl(ni, nj, nk, alpha, beta, C, A, B);
}
