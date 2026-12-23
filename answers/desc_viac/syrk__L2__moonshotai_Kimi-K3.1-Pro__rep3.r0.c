static inline double syrk_dot(const double *a, const double *b, long m)
{
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
    long k = 0;

    for (; k + 3 < m; k += 4) {
        s0 += a[k]     * b[k];
        s1 += a[k + 1] * b[k + 1];
        s2 += a[k + 2] * b[k + 2];
        s3 += a[k + 3] * b[k + 3];
    }

    double sum = (s0 + s1) + (s2 + s3);
    for (; k < m; ++k)
        sum += a[k] * b[k];

    return sum;
}

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    if (alpha == 0.0) {
        for (long i = 0; i < n; ++i) {
            double *ci = C + i * n;
            for (long j = 0; j <= i; ++j)
                ci[j] = beta * ci[j];
        }
        return;
    }

    /* Four rows are processed together. Full 4-by-2 tiles strictly below
       the diagonal reuse each loaded A value in several dot products. */
    for (long ii = 0; ii < n; ii += 4) {
        long nr = n - ii;
        if (nr > 4)
            nr = 4;

        if (nr != 4) {
            for (long r = 0; r < nr; ++r) {
                const long i = ii + r;
                const double *ai = A + i * m;
                double *ci = C + i * n;

                for (long j = 0; j <= i; ++j) {
                    const double sum = syrk_dot(ai, A + j * m, m);
                    ci[j] = alpha * sum + beta * ci[j];
                }
            }
            continue;
        }

        const double *a0 = A + ii * m;
        const double *a1 = a0 + m;
        const double *a2 = a1 + m;
        const double *a3 = a2 + m;

        double *c0 = C + ii * n;
        double *c1 = c0 + n;
        double *c2 = c1 + n;
        double *c3 = c2 + n;

        for (long jj = 0; jj < ii; jj += 2) {
            const double *b0 = A + jj * m;
            const double *b1 = b0 + m;

            double s00 = 0.0, s01 = 0.0;
            double s10 = 0.0, s11 = 0.0;
            double s20 = 0.0, s21 = 0.0;
            double s30 = 0.0, s31 = 0.0;

            for (long k = 0; k < m; ++k) {
                const double bv0 = b0[k];
                const double bv1 = b1[k];
                double av = a0[k];

                s00 += av * bv0;
                s01 += av * bv1;

                av = a1[k];
                s10 += av * bv0;
                s11 += av * bv1;

                av = a2[k];
                s20 += av * bv0;
                s21 += av * bv1;

                av = a3[k];
                s30 += av * bv0;
                s31 += av * bv1;
            }

            c0[jj]     = alpha * s00 + beta * c0[jj];
            c0[jj + 1] = alpha * s01 + beta * c0[jj + 1];
            c1[jj]     = alpha * s10 + beta * c1[jj];
            c1[jj + 1] = alpha * s11 + beta * c1[jj + 1];
            c2[jj]     = alpha * s20 + beta * c2[jj];
            c2[jj + 1] = alpha * s21 + beta * c2[jj + 1];
            c3[jj]     = alpha * s30 + beta * c3[jj];
            c3[jj + 1] = alpha * s31 + beta * c3[jj + 1];
        }

        /* Finish the diagonal 4-by-4 triangle. */
        for (long r = 0; r < 4; ++r) {
            const long i = ii + r;
            const double *ai = A + i * m;
            double *ci = C + i * n;

            for (long j = ii; j <= i; ++j) {
                const double sum = syrk_dot(ai, A + j * m, m);
                ci[j] = alpha * sum + beta * ci[j];
            }
        }
    }
}
