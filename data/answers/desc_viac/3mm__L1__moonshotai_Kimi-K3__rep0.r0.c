/*
 * mm3: computes the matrix product chain
 *   E = A * B   (ni x nk) * (nk x nj)  -> E is ni x nj
 *   F = C * D   (nj x nm) * (nm x nl)  -> F is nj x nl
 *   G = E * F   (ni x nj) * (nj x nl)  -> G is ni x nl
 *
 * All matrices are stored row-major.
 */

/*
 * Multiply X (m x p) by Y (p x n) and store the result in out (m x n).
 * The i-k-j loop order accesses all arrays along contiguous rows, so the
 * innermost loop is easily vectorizable by the compiler.
 */
static void matmul(long m, long n, long p,
                   double *restrict out,
                   const double *restrict X,
                   const double *restrict Y)
{
    for (long i = 0; i < m; i++) {
        double *restrict orow = out + i * n;
        const double *restrict xrow = X + i * p;

        for (long j = 0; j < n; j++)
            orow[j] = 0.0;

        for (long k = 0; k < p; k++) {
            const double x = xrow[k];
            const double *restrict yrow = Y + k * n;

            for (long j = 0; j < n; j++)
                orow[j] += x * yrow[j];
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D, double *G)
{
    /* E (ni x nj) = A (ni x nk) * B (nk x nj) */
    matmul(ni, nj, nk, E, A, B);

    /* F (nj x nl) = C (nj x nm) * D (nm x nl) */
    matmul(nj, nl, nm, F, C, D);

    /* G (ni x nl) = E (ni x nj) * F (nj x nl) */
    matmul(ni, nl, nj, G, E, F);
}
