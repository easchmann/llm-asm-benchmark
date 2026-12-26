/*
 * trmm: B = alpha * A^T * B
 *
 * A : m x m unit lower triangular, row-major. Only the strictly lower part
 *     (entries A[k*m + i] with k > i) is used; the diagonal is implicitly 1
 *     and other entries contain garbage that must be ignored.
 * B : m x n, row-major, overwritten with the result.
 *
 * Element (i, j) of the result is:
 *     sum_k A^T(i,k) * B(k,j) = sum_k A(k,i) * B(k,j)
 * Since A is unit lower triangular, A(k,i) is nonzero only for k >= i
 * (with A(i,i) = 1), so:
 *     result(i,j) = B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j)
 *
 * Because result row i depends only on old rows i..m-1 of B, the update can
 * be performed in place by sweeping rows in increasing order: rows below i
 * have not been overwritten yet when row i is computed. A temporary row of
 * length n (a VLA) holds the working copy of the result row.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    double tmp[n];

    for (long i = 0; i < m; i++) {
        /* Save the old row i of B (its diagonal term). */
        const double *restrict oldrow = B + (size_t)i * (size_t)n;
        for (long j = 0; j < n; j++) {
            tmp[j] = oldrow[j];
        }

        /* Accumulate sum_{k=i+1}^{m-1} A(k,i) * row_k(B).
         * A(k,i) = A[k*m + i], valid only for k > i (strictly lower part). */
        for (long k = i + 1; k < m; k++) {
            const double a = A[(size_t)k * (size_t)m + (size_t)i];
            const double *restrict brow = B + (size_t)k * (size_t)n;
            for (long j = 0; j < n; j++) {
                tmp[j] += a * brow[j];
            }
        }

        /* Scale by alpha and store the result into row i of B. */
        double *restrict outrow = B + (size_t)i * (size_t)n;
        if (alpha == 1.0) {
            for (long j = 0; j < n; j++) {
                outrow[j] = tmp[j];
            }
        } else {
            for (long j = 0; j < n; j++) {
                outrow[j] = alpha * tmp[j];
            }
        }
    }
}
