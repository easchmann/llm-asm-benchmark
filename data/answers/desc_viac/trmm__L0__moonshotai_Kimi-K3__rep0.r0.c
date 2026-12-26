/*
 * trmm - triangular matrix multiply (unit lower triangular, row-major)
 *
 * Computes in place, for each (i, j):
 *   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
 *
 * A is m x m (unit lower triangular: diagonal taken as 1, only entries
 * below the diagonal are used). B is m x n, input and output.
 * A and B do not overlap. m, n >= 1.
 *
 * Plain C11, x86-64 Linux/gcc, no SIMD intrinsics or inline asm.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    long i, j, k;

    for (i = 0; i < m; i++) {
        double *bi = B + i * n;

        /* bi[j] += A[k][i] * bk[j] for k = i+1 .. m-1.
         * Accumulation per element is in ascending k order, matching
         * the reference computation bit-for-bit. Rows k > i have not
         * been modified yet, so in-place operation is safe. */
        for (k = i + 1; k < m; k++) {
            const double a = A[k * m + i];
            const double *bk = B + k * n;
            for (j = 0; j < n; j++)
                bi[j] += a * bk[j];
        }

        for (j = 0; j < n; j++)
            bi[j] = alpha * bi[j];
    }
}
