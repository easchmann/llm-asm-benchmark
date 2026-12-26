/*
 * trmm:  B <- alpha * L * B
 *
 * L is the unit lower triangular matrix implied by A: diagonal entries
 * are taken as 1 and only the strictly lower triangle (A[k][i], k > i)
 * is read.  A is m x m, B is m x n, both row-major.  B is overwritten.
 *
 * The rows of B are updated top to bottom (row 0 first).  Row i only
 * reads rows k > i, which have not been modified yet, so the in-place
 * update reproduces the required semantics exactly:
 *
 *     B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j] )
 *
 * The loops are arranged so the innermost loop walks along a row of B,
 * giving unit-stride access (an axpy per contributing row k).
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; i++) {
        double *restrict bi = B + i * n;

        /* bi[j] += sum_{k=i+1}^{m-1} A[k][i] * B[k][j] */
        for (long k = i + 1; k < m; k++) {
            const double a = A[k * m + i];
            const double *restrict bk = B + k * n;
            for (long j = 0; j < n; j++)
                bi[j] += a * bk[j];
        }

        /* bi[j] = alpha * bi[j] */
        for (long j = 0; j < n; j++)
            bi[j] *= alpha;
    }
}
