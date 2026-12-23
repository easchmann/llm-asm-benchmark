/*
 * trmm: B <- alpha * A^T * B
 *
 * A is an m x m unit lower triangular matrix (row-major). Only the
 * entries below the diagonal are read; the diagonal is implicitly 1
 * and everything else is ignored.
 * B is an m x n matrix (row-major), overwritten with the result.
 *
 * Row i of A^T * B is:
 *     (A^T B)(i,j) = B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j)
 *
 * Processing rows top-down (i = 0, 1, ..., m-1) is safe in place:
 * row i of the result only needs rows k > i of the original B, which
 * have not been overwritten yet.
 */

void trmm(long m, long n, double alpha,
          const double *A, double *B)
{
    for (long i = 0; i < m; ++i) {
        double *bi = B + i * n;

        /* Contribution of the implicit unit diagonal: alpha * B(i,j). */
        for (long j = 0; j < n; ++j)
            bi[j] *= alpha;

        /* Add alpha * A(k,i) * B(k,j) for each k > i. */
        const double *a  = A + (i + 1) * m + i;  /* walks down column i */
        const double *bk = B + (i + 1) * n;      /* walks down rows of B */
        for (long k = i + 1; k < m; ++k) {
            const double c = alpha * (*a);
            for (long j = 0; j < n; ++j)
                bi[j] += c * bk[j];
            a  += m;
            bk += n;
        }
    }
}
