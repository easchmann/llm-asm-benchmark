/* Transformed-C control for 3mm, stronger variant: i-k-j order (as xform.c) plus 4-way unroll-and-jam of i.
   Same summation order per element as ref.c, bit-identical. No intrinsics. */
static void mm(long n, long m, long p, double *restrict X, const double *restrict P, const double *restrict Q)
{
    /* X (n x p) = P (n x m) * Q (m x p) */
    for (long i = 0; i < n * p; i++)
        X[i] = 0.0;
    long i = 0;
    for (; i + 4 <= n; i += 4) {
        double *x0 = X + i * p, *x1 = x0 + p, *x2 = x1 + p, *x3 = x2 + p;
        for (long k = 0; k < m; k++) {
            double a0 = P[i * m + k], a1 = P[(i + 1) * m + k], a2 = P[(i + 2) * m + k], a3 = P[(i + 3) * m + k];
            const double *q = Q + k * p;
            for (long j = 0; j < p; j++) {
                double b = q[j];
                x0[j] += a0 * b;
                x1[j] += a1 * b;
                x2[j] += a2 * b;
                x3[j] += a3 * b;
            }
        }
    }
    for (; i < n; i++) {
        double *x = X + i * p;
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
