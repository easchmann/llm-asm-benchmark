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
 * scaled/accumulated into at iteration i = k, which happens later. This makes
 * the in-place update safe. Columns of B are processed in blocks to keep the
 * innermost loop accessing contiguous memory.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const long NB = 64; /* column block size for B */

    for (long j0 = 0; j0 < n; j0 += NB) {
        long j1 = j0 + NB;
        if (j1 > n)
            j1 = n;

        for (long i = 0; i < m; i++) {
            double *dst = B + (size_t)i * (size_t)n;

            /* Start with alpha * B(i, j0..j1-1). */
            for (long j = j0; j < j1; j++)
                dst[j] *= alpha;

            /* Add the contributions from rows below: A(k, i) * B(k, .). */
            for (long k = i + 1; k < m; k++) {
                double a = A[(size_t)k * (size_t)m + (size_t)i];
                if (a == 0.0)
                    continue;

                const double *src = B + (size_t)k * (size_t)n;
                for (long j = j0; j < j1; j++)
                    dst[j] += a * src[j];
            }
        }
    }
}
