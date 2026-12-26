static inline double syrk_dot(long m, const double *a, const double *b)
{
    long k = 0;
    double s0 = 0.0;
    double s1 = 0.0;
    double s2 = 0.0;
    double s3 = 0.0;

    for (; k + 3 < m; k += 4) {
        s0 += a[k]     * b[k];
        s1 += a[k + 1] * b[k + 1];
        s2 += a[k + 2] * b[k + 2];
        s3 += a[k + 3] * b[k + 3];
    }

    double s = (s0 + s1) + (s2 + s3);
    for (; k < m; ++k)
        s += a[k] * b[k];

    return s;
}

/* Compute one row by four columns of the product. */
static inline void syrk_1x4(long m, double alpha, double beta,
                            double *c, const double *a, const double *b0)
{
    const double *b1 = b0 + m;
    const double *b2 = b1 + m;
    const double *b3 = b2 + m;

    double s00 = 0.0, s01 = 0.0;
    double s10 = 0.0, s11 = 0.0;
    double s20 = 0.0, s21 = 0.0;
    double s30 = 0.0, s31 = 0.0;

    long k = 0;
    for (; k + 1 < m; k += 2) {
        const double x0 = a[k];
        const double x1 = a[k + 1];

        s00 += x0 * b0[k];
        s01 += x1 * b0[k + 1];
        s10 += x0 * b1[k];
        s11 += x1 * b1[k + 1];
        s20 += x0 * b2[k];
        s21 += x1 * b2[k + 1];
        s30 += x0 * b3[k];
        s31 += x1 * b3[k + 1];
    }

    double s0 = s00 + s01;
    double s1 = s10 + s11;
    double s2 = s20 + s21;
    double s3 = s30 + s31;

    if (k < m) {
        const double x = a[k];
        s0 += x * b0[k];
        s1 += x * b1[k];
        s2 += x * b2[k];
        s3 += x * b3[k];
    }

    c[0] = alpha * s0 + beta * c[0];
    c[1] = alpha * s1 + beta * c[1];
    c[2] = alpha * s2 + beta * c[2];
    c[3] = alpha * s3 + beta * c[3];
}

/* Compute two rows by four columns of the product. */
static inline void syrk_2x4(long m, double alpha, double beta,
                            double *c0, double *c1,
                            const double *a0, const double *a1,
                            const double *b0)
{
    const double *b1 = b0 + m;
    const double *b2 = b1 + m;
    const double *b3 = b2 + m;

    double s00 = 0.0, s01 = 0.0, s02 = 0.0, s03 = 0.0;
    double s10 = 0.0, s11 = 0.0, s12 = 0.0, s13 = 0.0;

    for (long k = 0; k < m; ++k) {
        const double x0 = a0[k];
        const double x1 = a1[k];
        const double y0 = b0[k];
        const double y1 = b1[k];
        const double y2 = b2[k];
        const double y3 = b3[k];

        s00 += x0 * y0;
        s01 += x0 * y1;
        s02 += x0 * y2;
        s03 += x0 * y3;
        s10 += x1 * y0;
        s11 += x1 * y1;
        s12 += x1 * y2;
        s13 += x1 * y3;
    }

    c0[0] = alpha * s00 + beta * c0[0];
    c0[1] = alpha * s01 + beta * c0[1];
    c0[2] = alpha * s02 + beta * c0[2];
    c0[3] = alpha * s03 + beta * c0[3];
    c1[0] = alpha * s10 + beta * c1[0];
    c1[1] = alpha * s11 + beta * c1[1];
    c1[2] = alpha * s12 + beta * c1[2];
    c1[3] = alpha * s13 + beta * c1[3];
}

static inline void syrk_2x1(long m, double alpha, double beta,
                            double *c0, double *c1,
                            const double *a0, const double *a1,
                            const double *b)
{
    double s0 = 0.0;
    double s1 = 0.0;

    for (long k = 0; k < m; ++k) {
        const double y = b[k];
        s0 += a0[k] * y;
        s1 += a1[k] * y;
    }

    *c0 = alpha * s0 + beta * *c0;
    *c1 = alpha * s1 + beta * *c1;
}

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    if (alpha == 0.0) {
        if (beta == 1.0)
            return;

        if (beta == 0.0) {
            for (long i = 0; i < n; ++i) {
                double *ci = C + i * n;
                for (long j = 0; j <= i; ++j)
                    ci[j] = 0.0;
            }
        } else {
            for (long i = 0; i < n; ++i) {
                double *ci = C + i * n;
                for (long j = 0; j <= i; ++j)
                    ci[j] *= beta;
            }
        }
        return;
    }

    /*
       Process columns in panels so that the A rows forming a panel are
       reused from cache. The target panel size is approximately 256 KiB.
     */
    long panel = 32768L / m;
    if (panel < 4)
        panel = 4;
    else if (panel > 128)
        panel = 128;
    panel &= ~3L;

    for (long jp = 0; jp < n; ) {
        const long remaining = n - jp;
        const long width = remaining < panel ? remaining : panel;
        const long je = jp + width;
        long i = jp;

        /* Triangular part intersecting this column panel. */
        for (; i + 1 < je; i += 2) {
            const double *a0 = A + i * m;
            const double *a1 = a0 + m;
            double *c0 = C + i * n;
            double *c1 = c0 + n;
            long j = jp;

            for (; j + 3 <= i; j += 4)
                syrk_2x4(m, alpha, beta, c0 + j, c1 + j,
                         a0, a1, A + j * m);

            for (; j <= i; ++j)
                syrk_2x1(m, alpha, beta, c0 + j, c1 + j,
                         a0, a1, A + j * m);

            c1[i + 1] = alpha * syrk_dot(m, a1, a1)
                        + beta * c1[i + 1];
        }

        if (i < je) {
            const double *a0 = A + i * m;
            double *c0 = C + i * n;
            long j = jp;

            for (; j + 3 <= i; j += 4)
                syrk_1x4(m, alpha, beta, c0 + j, a0, A + j * m);

            for (; j <= i; ++j)
                c0[j] = alpha * syrk_dot(m, a0, A + j * m)
                        + beta * c0[j];
        }

        /* Full rectangular part below the panel. */
        i = je;
        for (; i + 1 < n; i += 2) {
            const double *a0 = A + i * m;
            const double *a1 = a0 + m;
            double *c0 = C + i * n;
            double *c1 = c0 + n;
            long j = jp;

            for (; j + 3 < je; j += 4)
                syrk_2x4(m, alpha, beta, c0 + j, c1 + j,
                         a0, a1, A + j * m);

            for (; j < je; ++j)
                syrk_2x1(m, alpha, beta, c0 + j, c1 + j,
                         a0, a1, A + j * m);
        }

        if (i < n) {
            const double *a0 = A + i * m;
            double *c0 = C + i * n;
            long j = jp;

            for (; j + 3 < je; j += 4)
                syrk_1x4(m, alpha, beta, c0 + j, a0, A + j * m);

            for (; j < je; ++j)
                c0[j] = alpha * syrk_dot(m, a0, A + j * m)
                        + beta * c0[j];
        }

        jp = je;
    }
}
