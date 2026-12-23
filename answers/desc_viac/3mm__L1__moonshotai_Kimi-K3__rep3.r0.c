/* mm3: chained matrix multiplication
 *
 *   E = A * B   (ni x nk) * (nk x nj)  -> E is ni x nj
 *   F = C * D   (nj x nm) * (nm x nl)  -> F is nj x nl
 *   G = E * F   (ni x nj) * (nj x nl)  -> G is ni x nl
 *
 * All matrices are row-major and pairwise non-overlapping.
 */

/* Out (m x n) = X (m x k) * Y (k x n), all row-major.
 *
 * Uses ikj loop order (so each output element is accumulated in
 * ascending k order, matching the natural summation order) with a
 * 4-row by 4-column register block for the main kernel.
 */
static void matmul(double *restrict Out, const double *restrict X,
                   const double *restrict Y, long m, long k, long n)
{
    long i, p, j;

    for (i = 0; i < m; i++) {
        double *Oi = Out + i * n;
        for (j = 0; j < n; j++)
            Oi[j] = 0.0;
    }

    i = 0;
    for (; i + 4 <= m; i += 4) {
        double *restrict O0 = Out + (i + 0) * n;
        double *restrict O1 = Out + (i + 1) * n;
        double *restrict O2 = Out + (i + 2) * n;
        double *restrict O3 = Out + (i + 3) * n;
        const double *X0 = X + (i + 0) * k;
        const double *X1 = X + (i + 1) * k;
        const double *X2 = X + (i + 2) * k;
        const double *X3 = X + (i + 3) * k;

        for (p = 0; p < k; p++) {
            const double x0 = X0[p];
            const double x1 = X1[p];
            const double x2 = X2[p];
            const double x3 = X3[p];
            const double *restrict Yp = Y + p * n;

            for (j = 0; j + 4 <= n; j += 4) {
                const double y0 = Yp[j + 0];
                const double y1 = Yp[j + 1];
                const double y2 = Yp[j + 2];
                const double y3 = Yp[j + 3];

                O0[j + 0] += x0 * y0;
                O0[j + 1] += x0 * y1;
                O0[j + 2] += x0 * y2;
                O0[j + 3] += x0 * y3;

                O1[j + 0] += x1 * y0;
                O1[j + 1] += x1 * y1;
                O1[j + 2] += x1 * y2;
                O1[j + 3] += x1 * y3;

                O2[j + 0] += x2 * y0;
                O2[j + 1] += x2 * y1;
                O2[j + 2] += x2 * y2;
                O2[j + 3] += x2 * y3;

                O3[j + 0] += x3 * y0;
                O3[j + 1] += x3 * y1;
                O3[j + 2] += x3 * y2;
                O3[j + 3] += x3 * y3;
            }
            for (; j < n; j++) {
                const double y = Yp[j];
                O0[j] += x0 * y;
                O1[j] += x1 * y;
                O2[j] += x2 * y;
                O3[j] += x3 * y;
            }
        }
    }

    for (; i < m; i++) {
        double *restrict Oi = Out + i * n;
        const double *Xi = X + i * k;

        for (p = 0; p < k; p++) {
            const double x = Xi[p];
            const double *restrict Yp = Y + p * n;

            for (j = 0; j < n; j++)
                Oi[j] += x * Yp[j];
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
         const double *A, const double *B, double *F, const double *C,
         const double *D, double *G)
{
    matmul(E, A, B, ni, nk, nj); /* E (ni x nj) = A (ni x nk) * B (nk x nj) */
    matmul(F, C, D, nj, nm, nl); /* F (nj x nl) = C (nj x nm) * D (nm x nl) */
    matmul(G, E, F, ni, nj, nl); /* G (ni x nl) = E (ni x nj) * F (nj x nl) */
}
