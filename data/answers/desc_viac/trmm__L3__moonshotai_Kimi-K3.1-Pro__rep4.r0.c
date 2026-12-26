void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /* (A^T * B)(i,j) = B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j).
       Process rows in increasing order so every B row read is still an
       original input row. */
    for (long i = 0; i < m; ++i) {
        double *bi = B + i * n;

        for (long j = 0; j < n; ++j) {
            bi[j] = alpha * bi[j];
        }

        for (long k = i + 1; k < m; ++k) {
            const double a = alpha * A[k * m + i];
            const double *bk = B + k * n;

            for (long j = 0; j < n; ++j) {
                bi[j] += a * bk[j];
            }
        }
    }
}
