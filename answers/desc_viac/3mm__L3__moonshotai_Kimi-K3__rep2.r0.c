/* mm3: G = (A*B) * (C*D), using E and F as scratch for the two products. */

static void matmul(double *restrict C,
                   const double *restrict A,
                   const double *restrict B,
                   long m, long k, long n)
{
    /* C (m x n) = A (m x k) * B (k x n), row-major. */
    for (long i = 0; i < m; i++) {
        double *restrict Ci = C + i * n;
        const double *restrict Ai = A + i * k;
        for (long j = 0; j < n; j++)
            Ci[j] = 0.0;
        for (long kk = 0; kk < k; kk++) {
            const double a = Ai[kk];
            const double *restrict Bk = B + kk * n;
            for (long j = 0; j < n; j++)
                Ci[j] += a * Bk[j];
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E (ni x nj) = A (ni x nk) * B (nk x nj) */
    matmul(E, A, B, ni, nk, nj);
    /* F (nj x nl) = C (nj x nm) * D (nm x nl) */
    matmul(F, C, D, nj, nm, nl);
    /* G (ni x nl) = E (ni x nj) * F (nj x nl) */
    matmul(G, E, F, ni, nj, nl);
}
