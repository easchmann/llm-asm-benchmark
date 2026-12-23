/*
 * mvt -- matrix-vector product and transposed matrix-vector product,
 *        accumulating into x1 and x2:
 *
 *          x1[i] += sum_j A[i][j] * y_1[j]
 *          x2[i] += sum_j A[j][i] * y_2[j]
 *
 * A is n x n, row-major:  A(i,j) == A[i*n + j].
 *
 * This implementation sweeps A exactly once, in two dimensionally tiled
 * blocks, so that:
 *   - every element of A is fetched from main memory a single time and
 *     used for both the x1 and the x2 contribution;
 *   - the x1 dot products walk a matrix row contiguously;
 *   - the x2 accumulation is performed as a contiguous row "axpy"
 *     (instead of striding down a column of A), which keeps the active
 *     x2 slice cache resident and is auto-vectorizable;
 *   - for every output element the arithmetic is performed in exactly
 *     the same order as the straightforward definition, so the produced
 *     values match the reference loop nest bit for bit.
 */

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* The caller guarantees that no two arrays overlap, so
     * restrict-qualified aliases are valid and let the compiler
     * vectorize the inner row update. */
    double       *restrict X1 = x1;
    double       *restrict X2 = x2;
    const double *restrict Y1 = y_1;
    const double *restrict Y2 = y_2;
    const double *restrict M  = A;

    const long T = 128;                 /* tile side length (in elements) */

    for (long r0 = 0; r0 < n; r0 += T) {
        long r1 = r0 + T;
        if (r1 > n) r1 = n;

        for (long c0 = 0; c0 < n; c0 += T) {
            long c1 = c0 + T;
            if (c1 > n) c1 = n;

            /*
             * Process the tile M[r0..r1)[c0..c1).  Each row of the tile
             * is read once and contributes both to X1[r] (dot product)
             * and to X2[c0..c1) (row axpy).  Because c contributions to
             * X1[r] and r contributions to X2[c] are applied in strictly
             * increasing index order, results are identical to the
             * reference loops.
             */
            for (long r = r0; r < r1; r++) {
                const double *restrict row = M + r * n;
                double acc = X1[r];
                double yr  = Y2[r];

                for (long c = c0; c < c1; c++)
                    acc += row[c] * Y1[c];
                X1[r] = acc;

                for (long c = c0; c < c1; c++)
                    X2[c] += row[c] * yr;
            }
        }
    }
}
