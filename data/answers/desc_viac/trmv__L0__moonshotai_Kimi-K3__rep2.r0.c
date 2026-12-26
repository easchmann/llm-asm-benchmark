/*
 * trmv - lower-triangular matrix-vector product.
 *
 * Computes y = L * x, where L is an n x n row-major matrix whose
 * lower triangle (including the diagonal) holds the matrix data.
 * Entries above the diagonal are ignored.
 *
 * Plain C11, no external dependencies.
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    const double *row = L;

    for (long i = 0; i < n; i++, row += n) {
        const long m = i + 1;   /* entries 0..i of this row are valid */

        /* Four independent accumulators to expose instruction-level
           parallelism in the dot product. */
        double s0 = 0.0;
        double s1 = 0.0;
        double s2 = 0.0;
        double s3 = 0.0;

        long j = 0;
        for (; j + 4 <= m; j += 4) {
            s0 += row[j    ] * x[j    ];
            s1 += row[j + 1] * x[j + 1];
            s2 += row[j + 2] * x[j + 2];
            s3 += row[j + 3] * x[j + 3];
        }
        for (; j < m; j++)
            s0 += row[j] * x[j];

        y[i] = (s0 + s1) + (s2 + s3);
    }
}
