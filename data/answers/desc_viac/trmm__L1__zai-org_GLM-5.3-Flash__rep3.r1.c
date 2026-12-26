/*
 * trmm: B <- alpha * (A^T * B), where A is m x m unit lower triangular
 * (unit diagonal, only strictly-lower entries A[k][i] with k > i are read)
 * and B is m x n, both row-major. B is updated in place.
 *
 * The spec updates rows in increasing order of i:
 *     B[i][j] <- alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
 * with B[k][j] for k > i still holding their original values, since rows
 * below i have not been touched yet. We implement this equivalently by
 * first scaling row i by alpha, then accumulating
 * alpha * A[k][i] * B[k][j] into it; only row i is written, so the
 * source rows k > i remain the original values, matching the spec.
 *
 * Loop nesting is chosen so the innermost loop streams over contiguous
 * memory (row k of B). No SIMD, no inline asm, C11 only.
 * Index arithmetic uses long directly (no size_t) to avoid pulling in
 * headers beyond the allowed set.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; i++) {
        double * restrict Bi = B + i * n;

        /* Scale row i by alpha (part of alpha * (B[i][j] + ...)). */
        for (long j = 0; j < n; j++) {
            Bi[j] *= alpha;
        }

        /* Accumulate alpha * A[k][i] * B[k][j] over k = i+1 .. m-1. */
        for (long k = i + 1; k < m; k++) {
            double a = alpha * A[k * m + i];
            if (a == 0.0) {
                continue;   /* skip dead work; exact no-op either way */
            }
            const double * restrict Bk = B + k * n;
            for (long j = 0; j < n; j++) {
                Bi[j] += a * Bk[j];
            }
        }
    }
}
