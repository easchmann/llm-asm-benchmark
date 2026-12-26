/*
 * trmm: B := alpha * op(A) * B, where A is an m x m unit lower
 * triangular matrix (only entries below the diagonal are used; the
 * diagonal is implicitly 1) and B is an m x n matrix.
 *
 * Specifically, for each i in [0, m), j in [0, n):
 *     B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Because row i of B is updated only from rows k > i (which have not
 * been modified yet when processing row i in increasing order), the
 * computation can be performed in place.  The loops below reorder the
 * work so that, for each (i, j), the additions still occur in the same
 * increasing-k order as the reference loop nest, while giving the
 * compiler long unit-stride inner loops to optimize.
 *
 * C11, no SIMD intrinsics, no inline assembly.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; i++) {
        double *Bi = B + i * n;

        /* Bi[j] += A[k][i] * B[k][j] for k = i+1 .. m-1 (in order) */
        for (long k = i + 1; k < m; k++) {
            const double a_ki = A[k * m + i];
            const double *Bk = B + k * n;
            for (long j = 0; j < n; j++)
                Bi[j] += a_ki * Bk[j];
        }

        /* Bi[j] *= alpha */
        for (long j = 0; j < n; j++)
            Bi[j] *= alpha;
    }
}
