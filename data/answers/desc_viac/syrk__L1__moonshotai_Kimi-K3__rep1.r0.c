static double dot_product(long len, const double *x, const double *y)
{
    double sum = 0.0;

    for (long k = 0; k < len; ++k) {
        sum += x[k] * y[k];
    }

    return sum;
}

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i = 0;

    /* Process four rows at a time to reuse each A[j] row. */
    for (; n - i >= 4; i += 4) {
        const double *a0 = A + i * m;
        const double *a1 = a0 + m;
        const double *a2 = a1 + m;
        const double *a3 = a2 + m;

        double *c0 = C + i * n;
        double *c1 = c0 + n;
        double *c2 = c1 + n;
        double *c3 = c2 + n;

        for (long j = 0; j < i; ++j) {
            const double *aj = A + j * m;
            double s0 = 0.0;
            double s1 = 0.0;
            double s2 = 0.0;
            double s3 = 0.0;

            for (long k = 0; k < m; ++k) {
                const double v = aj[k];
                s0 += a0[k] * v;
                s1 += a1[k] * v;
                s2 += a2[k] * v;
                s3 += a3[k] * v;
            }

            c0[j] = beta * c0[j] + alpha * s0;
            c1[j] = beta * c1[j] + alpha * s1;
            c2[j] = beta * c2[j] + alpha * s2;
            c3[j] = beta * c3[j] + alpha * s3;
        }

        /* Lower-triangular 4-by-4 block on the diagonal. */
        for (long r = 0; r < 4; ++r) {
            double *cr = C + (i + r) * n;
            const double *ar = A + (i + r) * m;

            for (long j = i; j <= i + r; ++j) {
                cr[j] = beta * cr[j] + alpha * dot_product(m, ar, A + j * m);
            }
        }
    }

    /* Remaining rows. */
    for (; i < n; ++i) {
        double *ci = C + i * n;
        const double *ai = A + i * m;

        for (long j = 0; j <= i; ++j) {
            ci[j] = beta * ci[j] + alpha * dot_product(m, ai, A + j * m);
        }
    }
}
