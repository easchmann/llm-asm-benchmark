/* mvt.c
 *
 *   x1[i] += sum_j A[i*n + j] * y_1[j]     (i.e. x1 += A   * y_1)
 *   x2[i] += sum_j A[j*n + i] * y_2[j]     (i.e. x2 += A^T * y_2)
 *
 * A is an n x n matrix in row-major order; x1 and x2 accumulate their
 * incoming values.  The implementation keeps the exact required signature,
 * uses only plain C11 and no library headers.
 */

void mvt(long n,
         double *x1,
         double *x2,
         const double *y_1,
         const double *y_2,
         const double *A)
{
    /* The arrays are known not to overlap.  Restrict-qualified local
     * pointers let the compiler rely on that without changing the
     * mandated signature. */
    double * restrict p1 = x1;
    double * restrict p2 = x2;
    const double * restrict q1 = y_1;
    const double * restrict q2 = y_2;
    const double * restrict a  = A;

    long i, j;

    /* ------------------------------------------------------------------
     *  x1 += A * y_1
     *
     *  Row i of A and y_1 are both contiguous, so this is a sequence of
     *  dot products that stream through both arrays.  Eight scalar partial
     *  sums are updated per unrolled step: they stay live in registers,
     *  keep the floating point dependency chain short, and the consecutive
     *  update of s[0..7] gives the compiler a SIMD-able pattern.
     * ------------------------------------------------------------------ */
    for (i = 0; i < n; ++i) {
        const double *row = a + i * n;
        double s[8];

        s[0] = 0.0;
        s[1] = 0.0;
        s[2] = 0.0;
        s[3] = 0.0;
        s[4] = 0.0;
        s[5] = 0.0;
        s[6] = 0.0;
        s[7] = 0.0;

        j = 0;
        for (; j + 8 <= n; j += 8) {
            s[0] += row[j + 0] * q1[j + 0];
            s[1] += row[j + 1] * q1[j + 1];
            s[2] += row[j + 2] * q1[j + 2];
            s[3] += row[j + 3] * q1[j + 3];
            s[4] += row[j + 4] * q1[j + 4];
            s[5] += row[j + 5] * q1[j + 5];
            s[6] += row[j + 6] * q1[j + 6];
            s[7] += row[j + 7] * q1[j + 7];
        }
        for (; j < n; ++j) {
            s[0] += row[j] * q1[j];
        }

        p1[i] += ((s[0] + s[1]) + (s[2] + s[3]))
              +  ((s[4] + s[5]) + (s[6] + s[7]));
    }

    /* ------------------------------------------------------------------
     *  x2 += A^T * y_2
     *
     *  A column-wise traversal of A would stride n doubles at a time and
     *  waste most of every fetched cache line.  Instead A is visited row by
     *  row (its native order) and, for a fixed chunk of eight column
     *  indices, eight partial sums are accumulated across all rows.  Every
     *  fetched 64-byte line is fully used, the partial sums live across the
     *  row loop (registers for the compiler), and x2 is written only once
     *  per eight columns.
     * ------------------------------------------------------------------ */
    {
        long i0;

        for (i0 = 0; i0 + 8 <= n; i0 += 8) {
            double s[8];

            s[0] = 0.0;
            s[1] = 0.0;
            s[2] = 0.0;
            s[3] = 0.0;
            s[4] = 0.0;
            s[5] = 0.0;
            s[6] = 0.0;
            s[7] = 0.0;

            for (j = 0; j < n; ++j) {
                const double *row = a + j * n + i0;
                double y = q2[j];

                s[0] += row[0] * y;
                s[1] += row[1] * y;
                s[2] += row[2] * y;
                s[3] += row[3] * y;
                s[4] += row[4] * y;
                s[5] += row[5] * y;
                s[6] += row[6] * y;
                s[7] += row[7] * y;
            }

            p2[i0 + 0] += s[0];
            p2[i0 + 1] += s[1];
            p2[i0 + 2] += s[2];
            p2[i0 + 3] += s[3];
            p2[i0 + 4] += s[4];
            p2[i0 + 5] += s[5];
            p2[i0 + 6] += s[6];
            p2[i0 + 7] += s[7];
        }

        /* At most seven leftover columns. */
        for (; i0 < n; ++i0) {
            double acc = 0.0;

            for (j = 0; j < n; ++j) {
                acc += a[j * n + i0] * q2[j];
            }

            p2[i0] += acc;
        }
    }
}
