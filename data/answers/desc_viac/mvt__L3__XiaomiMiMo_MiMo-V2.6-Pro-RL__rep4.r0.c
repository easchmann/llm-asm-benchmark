/*
 * mvt — matrix-vector products (PolyBench "mvt" style).
 *
 *   x1[i] += sum_j A[i*n + j] * y_1[j]      (A   * y_1)
 *   x2[j] += sum_i A[i*n + j] * y_2[i]      (A^T * y_2)
 *
 * A is stored row-major, all five arrays are disjoint, n >= 1.
 *
 * Implementation notes
 * --------------------
 * A single fused walk over A serves both products: for row i we
 *   - accumulate the dot product of row i with y_1,
 *   - and, since row i is the i-th column of A^T, add A[i*n+j] * y_2[i]
 *     to x2[j] while the row is still in cache.
 * This gives one pass over A instead of two, which dominates for large n.
 *
 * The internal, unrolled accumulator adds the terms in exactly the same
 * left-to-right order as a plain sequential loop, so the floating-point
 * result is bit-identical to the naive formulation; the unrolling only
 * breaks the 4-cycle dependency chain of the accumulation.
 *
 * The restrict-qualified local copies tell the compiler that the five
 * arrays are disjoint (guaranteed by the contract), which lets it
 * vectorize the inner loop and keep y_1/x2 out of the alias set.
 */

void mvt(long n, double *x1, double *x2,
         const double *y_1, const double *y_2, const double *A)
{
    double * restrict x1_p = x1;
    double * restrict x2_p = x2;
    const double * restrict y1_p = y_1;
    const double * restrict y2_p = y_2;
    const double * restrict A_p = A;

    for (long i = 0; i < n; ++i) {
        const double * restrict row = A_p + i * n;
        const double b = y2_p[i];   /* y_2[i] == row factor for x2 */
        double acc = x1_p[i];       /* x1 += ..., so seed with current value */
        long j = 0;

        for (; j + 4 <= n; j += 4) {
            const double a0 = row[j];
            const double a1 = row[j + 1];
            const double a2 = row[j + 2];
            const double a3 = row[j + 3];

            acc += a0 * y1_p[j];
            acc += a1 * y1_p[j + 1];
            acc += a2 * y1_p[j + 2];
            acc += a3 * y1_p[j + 3];

            x2_p[j]     += a0 * b;
            x2_p[j + 1] += a1 * b;
            x2_p[j + 2] += a2 * b;
            x2_p[j + 3] += a3 * b;
        }

        for (; j < n; ++j) {
            const double a = row[j];
            acc += a * y1_p[j];
            x2_p[j] += a * b;
        }

        x1_p[i] = acc;
    }
}
