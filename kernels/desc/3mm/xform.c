/* Transformed-C control for 3mm: each of the three i-j-k products interchanged to i-k-j (contiguous innermost
   loop). Same summation order per element as ref.c, so the result is bit-identical. No intrinsics. */
static void mm(long n, long m, long p, double *restrict X, const double *restrict P, const double *restrict Q)
{
    /* X (n x p) = P (n x m) * Q (m x p) */
    for (long i = 0; i < n; i++) {
        double *x = X + i * p;
        for (long j = 0; j < p; j++)
            x[j] = 0.0;
        for (long k = 0; k < m; k++) {
            double a = P[i * m + k];
            const double *q = Q + k * p;
            for (long j = 0; j < p; j++)
                x[j] += a * q[j];
        }
    }
}

void ref_3mm(long ni, long nj, long nk, long nl, long nm, double *restrict E, const double *restrict A,
             const double *restrict B, double *restrict F, const double *restrict C, const double *restrict D,
             double *restrict G)
{
    mm(ni, nk, nj, E, A, B);
    mm(nj, nm, nl, F, C, D);
    mm(ni, nj, nl, G, E, F);
}
