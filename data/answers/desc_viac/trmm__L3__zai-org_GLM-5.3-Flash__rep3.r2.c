/*
 * trmm: B := alpha * A^T * B, where A is m x m unit lower triangular and
 * B is m x n, both row-major.
 *
 * A^T is unit upper triangular, so for each row i of the result:
 *
 *   result(i, j) = alpha * ( B(i, j) + sum_{k = i+1}^{m-1} A(k, i) * B(k, j) )
 *
 * Rows are processed in increasing order of i. When row i is computed, rows
 * k > i still hold their original (input) values, because row k is only
 * modified at iteration i = k, which happens later. This makes the in-place
 * update safe. The contributions are accumulated into row i first (which
 * holds the original B(i, .)), and the whole row is scaled by alpha at the
 * end, so that alpha correctly multiplies both the diagonal term and the sum.
 * Columns of B are processed in blocks to keep the innermost loop accessing
 * contiguous memory.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const long NB = 64; /* column block size for B */

    for (long j0 = 0; j0 < n; j0 += NB) {
        long j1 = j0 + NB;
        if (j1 > n)
            j1 = n;

        for (long i = 0; i < m; i++) {
            double *dst = B + (long)i * n;

            /* dst currently holds the original B(i, j0..j1-1).
             * Add the contributions from rows below: A(k, i) * B(k, .).
             * Row k (> i) has not been touched yet in these columns. */
            for (long k = i + 1; k < m; k++) {
                double a = A[(long)k * m + (long)i];
                if (a == 0.0)
                    continue;

                const double *src = B + (long)k * n;
                for (long j = j0; j < j1; j++)
                    dst[j] += a * src[j];
            }

            /* Scale row i (diagonal term plus accumulated sum) by alpha. */
            for (long j = j0; j < j1; j++)
                dst[j] *= alpha;
        }
    }
}
