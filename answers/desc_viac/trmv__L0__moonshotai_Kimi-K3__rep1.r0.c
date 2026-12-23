void trmv(long n, const double *L, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *row = L + i * n;   /* row i of L; only columns 0..i are valid */
        long len = i + 1;
        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        long j = 0;

        /* 4-way unrolled main loop with independent accumulators */
        for (; j + 4 <= len; j += 4) {
            s0 += row[j    ] * x[j    ];
            s1 += row[j + 1] * x[j + 1];
            s2 += row[j + 2] * x[j + 2];
            s3 += row[j + 3] * x[j + 3];
        }

        /* remainder */
        for (; j < len; j++)
            s0 += row[j] * x[j];

        y[i] = (s0 + s1) + (s2 + s3);
    }
}
