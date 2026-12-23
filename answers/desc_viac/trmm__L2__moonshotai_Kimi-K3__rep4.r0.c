/*
 * trmm:  B := alpha * A^T * B
 *
 * A is an m-by-m unit lower triangular matrix, stored row-major
 * (A[k*m + i]).  Only the strictly lower triangle (k > i) is
 * referenced; the diagonal is implicitly 1 and the upper triangle
 * is ignored.
 *
 * B is an m-by-n matrix, stored row-major (B[i*n + j]); it is
 * overwritten with the result.
 *
 * Because A is unit lower triangular,
 *
 *     (A^T B)(i,j) = B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j)
 *
 * The update of row i reads only rows k > i, so sweeping i from
 * the first row to the last performs the in-place update while
 * every row it reads is still unmodified.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; ++i) {
        double *restrict bi = B + i * n;

        /* B(i,:) += A(k,i) * B(k,:)  for  k = i+1 .. m-1 */
        for (long k = i + 1; k < m; ++k) {
            const double aki = A[k * m + i];
            const double *restrict bk = B + k * n;
            for (long j = 0; j < n; ++j)
                bi[j] += aki * bk[j];
        }

        /* apply the scalar alpha to the finished row */
        for (long j = 0; j < n; ++j)
            bi[j] *= alpha;
    }
}
