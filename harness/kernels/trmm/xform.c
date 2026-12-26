/* Transformed-C control for trmm: the i-j-k nest interchanged to i-k-j. Row i of B is updated from rows k > i,
   which are not yet modified, exactly as in ref.c; each element sums its k terms in the same order and is then
   scaled by alpha, so the result is bit-identical. No intrinsics. */
void ref_trmm(long m, long n, double alpha, const double *restrict A, double *restrict B)
{
    for (long i = 0; i < m; i++) {
        double *bi = B + i * n;
        for (long k = i + 1; k < m; k++) {
            double a = A[k * m + i];
            const double *bk = B + k * n;
            for (long j = 0; j < n; j++)
                bi[j] += a * bk[j];
        }
        for (long j = 0; j < n; j++)
            bi[j] = alpha * bi[j];
    }
}
