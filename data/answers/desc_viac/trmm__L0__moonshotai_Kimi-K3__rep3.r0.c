/*
 * trmm:  B <- alpha * L * B
 *
 * L is the unit lower triangular factor stored in A: L(k, k) = 1,
 * L(k, i) = A[k*m + i] for k > i, and L(k, i) = 0 for k < i.
 * Entries of A on or above the diagonal are never read.
 *
 * Because the row index i increases, every row B[k, :] with k > i is
 * still unmodified when row B[i, :] is updated, so the in-place
 * computation is safe.  For each element the additions are performed
 * in ascending k order, matching the reference loop.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /* A and B do not overlap; restrict-qualified locals let the compiler
       vectorize the innermost row loops. */
    const double *restrict a = A;
    double *restrict b = B;

    for (long i = 0; i < m; ++i) {
        double *restrict bi = b + i * n;

        /* bi[j] += A[k*m+i] * B[k*n+j] for k = i+1 .. m-1 */
        for (long k = i + 1; k < m; ++k) {
            const double a_ki = a[k * m + i];
            const double *restrict bk = b + k * n;

            for (long j = 0; j < n; ++j)
                bi[j] += a_ki * bk[j];
        }

        /* bi[j] = alpha * bi[j] */
        for (long j = 0; j < n; ++j)
            bi[j] *= alpha;
    }
}
