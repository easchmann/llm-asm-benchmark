void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* Scale the initial C, avoiding a read when beta is zero. */
    if (beta == 0.0) {
        for (long i = 0; i < ni; ++i) {
            double *restrict c = C + i * nj;
            for (long j = 0; j < nj; ++j)
                c[j] = 0.0;
        }
    } else if (beta != 1.0) {
        for (long i = 0; i < ni; ++i) {
            double *restrict c = C + i * nj;
            for (long j = 0; j < nj; ++j)
                c[j] = beta * c[j];
        }
    }

    if (alpha == 0.0)
        return;

    /*
     * Cache-block the operation.  Full blocks use a 4-row by 4-k
     * register kernel; the innermost loop remains suitable for GCC's
     * automatic vectorizer.  All incomplete blocks use scalar-threshold
     * agnostic cleanup loops.
     */
    for (long ii = 0; ii < ni; ) {
        const long ie = (ni - ii < 16) ? ni : ii + 16;

        for (long jj = 0; jj < nj; ) {
            const long je = (nj - jj < 128) ? nj : jj + 128;
            const long jn = je - jj;

            for (long kk = 0; kk < nk; ) {
                const long ke = (nk - kk < 4) ? nk : kk + 4;

                if (ke - kk == 4) {
                    const double *restrict b0 = B + (kk + 0) * nj + jj;
                    const double *restrict b1 = B + (kk + 1) * nj + jj;
                    const double *restrict b2 = B + (kk + 2) * nj + jj;
                    const double *restrict b3 = B + (kk + 3) * nj + jj;

                    long i = ii;
                    for (; ie - i >= 4; i += 4) {
                        const double *ar0 = A + (i + 0) * nk + kk;
                        const double *ar1 = A + (i + 1) * nk + kk;
                        const double *ar2 = A + (i + 2) * nk + kk;
                        const double *ar3 = A + (i + 3) * nk + kk;

                        const double a00 = alpha * ar0[0];
                        const double a01 = alpha * ar0[1];
                        const double a02 = alpha * ar0[2];
                        const double a03 = alpha * ar0[3];
                        const double a10 = alpha * ar1[0];
                        const double a11 = alpha * ar1[1];
                        const double a12 = alpha * ar1[2];
                        const double a13 = alpha * ar1[3];
                        const double a20 = alpha * ar2[0];
                        const double a21 = alpha * ar2[1];
                        const double a22 = alpha * ar2[2];
                        const double a23 = alpha * ar2[3];
                        const double a30 = alpha * ar3[0];
                        const double a31 = alpha * ar3[1];
                        const double a32 = alpha * ar3[2];
                        const double a33 = alpha * ar3[3];

                        double *restrict c0 = C + (i + 0) * nj + jj;
                        double *restrict c1 = C + (i + 1) * nj + jj;
                        double *restrict c2 = C + (i + 2) * nj + jj;
                        double *restrict c3 = C + (i + 3) * nj + jj;

                        for (long j = 0; j < jn; ++j) {
                            double s0 = c0[j];
                            double s1 = c1[j];
                            double s2 = c2[j];
                            double s3 = c3[j];
                            double bv = b0[j];

                            s0 += a00 * bv;
                            s1 += a10 * bv;
                            s2 += a20 * bv;
                            s3 += a30 * bv;

                            bv = b1[j];
                            s0 += a01 * bv;
                            s1 += a11 * bv;
                            s2 += a21 * bv;
                            s3 += a31 * bv;

                            bv = b2[j];
                            s0 += a02 * bv;
                            s1 += a12 * bv;
                            s2 += a22 * bv;
                            s3 += a32 * bv;

                            bv = b3[j];
                            s0 += a03 * bv;
                            s1 += a13 * bv;
                            s2 += a23 * bv;
                            s3 += a33 * bv;

                            c0[j] = s0;
                            c1[j] = s1;
                            c2[j] = s2;
                            c3[j] = s3;
                        }
                    }

                    /* Remaining rows of a full four-k block. */
                    for (; i < ie; ++i) {
                        const double *ar = A + i * nk + kk;
                        const double w0 = alpha * ar[0];
                        const double w1 = alpha * ar[1];
                        const double w2 = alpha * ar[2];
                        const double w3 = alpha * ar[3];
                        double *restrict c = C + i * nj + jj;

                        for (long j = 0; j < jn; ++j) {
                            double s = c[j];
                            s += w0 * b0[j];
                            s += w1 * b1[j];
                            s += w2 * b2[j];
                            s += w3 * b3[j];
                            c[j] = s;
                        }
                    }
                } else {
                    /* Final one to three columns of A/rows of B. */
                    for (long i = ii; i < ie; ++i) {
                        const double *ar = A + i * nk;
                        double *restrict c = C + i * nj + jj;

                        for (long k = kk; k < ke; ++k) {
                            const double w = alpha * ar[k];
                            const double *restrict b = B + k * nj + jj;

                            for (long j = 0; j < jn; ++j)
                                c[j] += w * b[j];
                        }
                    }
                }

                kk = ke;
            }

            jj = je;
        }

        ii = ie;
    }
}
