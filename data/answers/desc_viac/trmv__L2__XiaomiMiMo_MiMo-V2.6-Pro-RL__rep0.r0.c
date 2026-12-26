/*
 * trmv -- y = L * x for the n x n lower triangular matrix L.
 *
 * Layout: L is row-major, element (i, j) lives at L[i*n + j]; only the
 * entries with j <= i are part of the matrix and everything above the
 * diagonal is ignored.  x and y have n elements each, n >= 1, y is
 * written in full (its incoming contents are irrelevant) and the arrays
 * do not overlap.
 *
 * Implementation notes:
 *
 * Each row is traversed left to right, so all traffic through L is
 * one sequential stream, which suits the prefetchers and the automatic
 * vectoriser best.  The row dot product is accumulated in eight
 * independent chains rather than in a single one; this removes the long
 * FP dependency chain and presents the compiler with a reduction it is
 * free to vectorise.  The terms are therefore not combined in exactly
 * the same order as in a naive double loop, so the result can differ by
 * a few ulps, but it is the same product to within ordinary rounding
 * error.
 */

void trmv(long n, const double *L, const double *x, double *y);

void trmv(long n, const double *L, const double *x, double *y)
{
    long i;

    for (i = 0; i < n; ++i) {
        const double *row = L + i * n;   /* row i, valid for j <= i     */
        const long m = i + 1;            /* number of relevant columns  */
        long j;

        double a0 = 0.0, a1 = 0.0, a2 = 0.0, a3 = 0.0;
        double a4 = 0.0, a5 = 0.0, a6 = 0.0, a7 = 0.0;

        /* main part: 8 products per iteration, 8 independent chains */
        for (j = 0; j + 8 <= m; j += 8) {
            a0 += row[j    ] * x[j    ];
            a1 += row[j + 1] * x[j + 1];
            a2 += row[j + 2] * x[j + 2];
            a3 += row[j + 3] * x[j + 3];
            a4 += row[j + 4] * x[j + 4];
            a5 += row[j + 5] * x[j + 5];
            a6 += row[j + 6] * x[j + 6];
            a7 += row[j + 7] * x[j + 7];
        }

        {
            double s = ((a0 + a1) + (a2 + a3)) + ((a4 + a5) + (a6 + a7));

            /* remaining 0..7 products, added left to right */
            for (; j < m; ++j) {
                s += row[j] * x[j];
            }

            y[i] = s;
        }
    }
}
