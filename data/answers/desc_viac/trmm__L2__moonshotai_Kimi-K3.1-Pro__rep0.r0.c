void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /*
     * Row i of A^T B is
     *
     *     B[i,:] + sum_{k=i+1}^{m-1} A[k,i] * B[k,:].
     *
     * Processing rows in increasing i order ensures that every B[k,:]
     * used on the right-hand side still contains its original value.
     */
    for (long i = 0; i < m; ++i) {
        double *bi = B + i * n;

        for (long k = i + 1; k < m; ++k) {
            const double aki = A[k * m + i];
            const double *bk = B + k * n;

            for (long j = 0; j < n; ++j) {
                bi[j] += aki * bk[j];
            }
        }

        for (long j = 0; j < n; ++j) {
            bi[j] *= alpha;
        }
    }
}
