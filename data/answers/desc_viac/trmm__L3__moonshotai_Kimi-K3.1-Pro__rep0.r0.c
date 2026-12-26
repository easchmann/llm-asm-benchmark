void trmm(long m, long n, double alpha, const double *A, double *B)
{
    if (alpha == 0.0) {
        for (long i = 0; i < m; ++i) {
            double *row = B + i * n;
            for (long j = 0; j < n; ++j) {
                row[j] = 0.0;
            }
        }
        return;
    }

    /*
     * Row i of A^T * B is
     *
     *   B[i] + sum_{k=i+1}^{m-1} A[k,i] * B[k].
     *
     * Processing rows in increasing order ensures that every source row
     * B[k] is still unmodified when it is used.
     */
    for (long i = 0; i < m; ++i) {
        double *bi = B + i * n;
        const double *a = A + i * m + i;
        const double *bk = bi;

        for (long k = i + 1; k < m; ++k) {
            a += m;
            bk += n;
            const double a_ki = *a;

            for (long j = 0; j < n; ++j) {
                bi[j] += a_ki * bk[j];
            }
        }

        if (alpha != 1.0) {
            for (long j = 0; j < n; ++j) {
                bi[j] *= alpha;
            }
        }
    }
}
