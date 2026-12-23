/* mm3: E = A*B, F = C*D, G = E*F  (all row-major) */

static void matmul(long m, long n, long p,
                   double *restrict C,
                   const double *restrict A,
                   const double *restrict B)
{
    /* C (m x n) = A (m x p) * B (p x n) */
    for (long i = 0; i < m; i++) {
        double *restrict Ci = C + i * n;
        const double *restrict Ai = A + i * p;

        for (long j = 0; j < n; j++)
            Ci[j] = 0.0;

        for (long k = 0; k < p; k++) {
            const double a = Ai[k];
            const double *restrict Bk = B + k * n;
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
    matmul(ni, nj, nk, E, A, B);

    /* F (nj x nl) = C (nj x nm) * D (nm x nl) */
    matmul(nj, nl, nm, F, C, D);

    /* G (ni x nl) = E (ni x nj) * F (nj x nl) */
    matmul(ni, nl, nj, G, E, F);
}
