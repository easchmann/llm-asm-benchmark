/* TRMM with a unit lower triangular matrix A (m x m) and row-major B (m x n).
 *
 * Required semantics, per row i of B (rows processed in increasing order):
 *
 *   B[i][j] <- alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Because rows are processed in increasing order, when row i is computed
 * the rows k = i+1..m-1 below it have not been modified yet, so they still
 * hold their original (input) values, exactly as the specification describes.
 * Only the strictly-lower triangular part of A is read (A[k][i] with k > i);
 * the unit diagonal is implicit and the upper part is ignored.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; i++) {
        double *Bi = B + i * n;

        /* Accumulate sum_{k=i+1}^{m-1} A[k][i] * B[k][j] into row i.
         * Rows k > i have not been touched yet at this point, so these
         * are the original input values of B, as required.
         */
        for (long k = i + 1; k < m; k++) {
            double a = A[k * m + i];
            const double *Bk = B + k * n;
            for (long j = 0; j < n; j++) {
                Bi[j] += a * Bk[j];
            }
        }

        /* Scale the completed row by alpha (unconditional, always applied). */
        for (long j = 0; j < n; j++) {
            Bi[j] *= alpha;
        }
    }
}
