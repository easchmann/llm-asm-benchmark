/*
 * mvt - two matrix-vector products with a row-major n x n matrix A:
 *
 *   x1[i] += sum_j A[i][j] * y_1[j]      (x1 += A   * y_1)
 *   x2[i] += sum_j A[j][i] * y_2[j]      (x2 += A^T * y_2)
 *
 * A is stored row-major: element (i, j) is A[i*n + j].
 * x1 and x2 are input/output (the result is added to their initial values),
 * the arrays never overlap and n >= 1.
 */

void mvt(long n, double *x1, double *x2,
         const double *y_1, const double *y_2, const double *A)
{
    /* Local copies of the pointers.  They do not change the signature, but
     * the restrict qualifiers tell the compiler that the arrays do not
     * alias each other (which is guaranteed by the specification). */
    double       * restrict X1 = x1;
    double       * restrict X2 = x2;
    const double * restrict Y1 = y_1;
    const double * restrict Y2 = y_2;
    const double * restrict M  = A;

    const unsigned long N = (unsigned long)n;

    /* ------------------- x1 += A * y_1 ------------------------------
     * One row of A at a time: the inner loop streams a row of A and the
     * vector y_1, both read sequentially.
     *
     * The sum is split into several partial sums so that the multiplier
     * has several independent accumulator chains to work on instead of a
     * single serial dependency.  The final combination is balanced. */
    for (unsigned long i = 0; i < N; ++i) {
        const double * restrict row = M + i * N;

        double s0 = X1[i], s1 = 0.0, s2 = 0.0, s3 = 0.0,
               s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;

        unsigned long j = 0;
        for (; j + 8 <= N; j += 8) {
            s0 += row[j + 0] * Y1[j + 0];
            s1 += row[j + 1] * Y1[j + 1];
            s2 += row[j + 2] * Y1[j + 2];
            s3 += row[j + 3] * Y1[j + 3];
            s4 += row[j + 4] * Y1[j + 4];
            s5 += row[j + 5] * Y1[j + 5];
            s6 += row[j + 6] * Y1[j + 6];
            s7 += row[j + 7] * Y1[j + 7];
        }
        for (; j < N; ++j)
            s0 += row[j] * Y1[j];

        X1[i] = ((s0 + s1) + (s2 + s3)) + ((s4 + s5) + (s6 + s7));
    }

    /* ------------------- x2 += A^T * y_2 ----------------------------
     * The accumulation runs over rows of A but writes x2, so the work is
     * blocked in i (the columns of A).  For a given block the innermost
     * loop walks over contiguous elements A[j][i0 .. i0+B-1] of one row,
     * and the touched slice of x2 stays resident in the L1 cache. */
    enum { TILE = 64 };

    for (unsigned long i0 = 0; i0 < N; i0 += TILE) {
        unsigned long i1 = i0 + TILE;
        if (i1 > N)
            i1 = N;
        const unsigned long w = i1 - i0;

        for (unsigned long j = 0; j < N; ++j) {
            const double * restrict arow = M + j * N + i0;
            const double y = Y2[j];

            for (unsigned long k = 0; k < w; ++k)
                X2[i0 + k] += arow[k] * y;
        }
    }
}
