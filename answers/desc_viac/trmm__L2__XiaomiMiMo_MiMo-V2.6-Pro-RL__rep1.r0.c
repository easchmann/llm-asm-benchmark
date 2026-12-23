/*
 * trmm:  B := alpha * A^T * B
 *
 * A is an m x m unit lower triangular matrix stored row-major
 * (element (r, c) at A[r*m + c]).  Only the strictly lower part is
 * meaningful: A[r][r] = 1 for all r, and A[r][c] = 0 for r < c.
 * B is an m x n matrix stored row-major (element (r, c) at B[r*n + c]);
 * it is overwritten in place with the result.
 *
 * (A^T B)[i][j] = sum_k A[k][i] * B[k][j]
 *               = B[i][j] + sum_{k = i+1..m-1} A[k][i] * B[k][j]
 *
 * Processing rows i = 0, 1, ..., m-1 in increasing order is safe in
 * place: the sum for row i only reads rows k > i, which have not been
 * overwritten yet (they are written later), while row i itself is only
 * read before it is modified.  Rows already processed never serve as a
 * source again.  Alpha is applied once per row after the accumulation.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    long i, j, k;

    for (i = 0; i < m; ++i) {
        double *const Bi = B + i * n;

        /* Bi[j] += sum_{k>i} A[k][i] * B[k][j]   (B rows k>i are pristine) */
        for (k = i + 1; k < m; ++k) {
            const double a = A[k * m + i];
            const double *const Bk = B + k * n;

            for (j = 0; j < n; ++j) {
                Bi[j] += a * Bk[j];
            }
        }

        /* Bi[j] *= alpha  (multiplication by 1.0 is exact, so skip it) */
        if (alpha != 1.0) {
            for (j = 0; j < n; ++j) {
                Bi[j] *= alpha;
            }
        }
    }
}
