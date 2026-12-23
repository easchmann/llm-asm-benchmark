/* trmm: B = alpha * A^T * B, where A is unit lower triangular (m x m),
   B is m x n, both row-major. Only the strictly lower part of A is read.
   The unit diagonal (value 1) contributes B[i][:] itself, scaled at the end. */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    long i, k, j;

    /* Process rows of B from top to bottom. Row i of the result needs the
       ORIGINAL values of rows i..m-1 of B. Since we only overwrite rows
       with index < i before reaching row i (ascending order), rows k > i
       still hold their original values when they are read. Rows with
       index < i are never read again after being overwritten, so the
       in-place update is safe. */
    for (i = 0; i < m; i++) {
        double *Bi = B + (long)i * n;

        /* Bi[j] starts as the unit-diagonal contribution (1 * B[i][j]),
           then accumulates sum_{k>i} A[k][i] * B[k][j]. */
        for (k = i + 1; k < m; k++) {
            double a = A[(long)k * m + i];   /* A(k, i), strictly lower part */
            const double *Bk = B + (long)k * n;
            if (a != 0.0) {
                for (j = 0; j < n; j++) {
                    Bi[j] += a * Bk[j];
                }
            }
        }

        /* Apply alpha, which also covers the diagonal contribution. */
        for (j = 0; j < n; j++) {
            Bi[j] *= alpha;
        }
    }
}
