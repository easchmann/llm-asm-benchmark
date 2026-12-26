/* mm3: G = (A B)(C D)
 *
 * A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl
 * E: ni x nj (scratch), F: nj x nl (scratch), G: ni x nl (output)
 * All matrices stored row-major.
 */

static void matmul(long m, long n, long p,
                   double *restrict C,
                   const double *restrict A,
                   const double *restrict B)
{
    /* C (m x n) = A (m x p) * B (p x n), all row-major.
       Cache-blocked ikj traversal; inner loop vectorizes. */
    const long IB = 64;   /* rows of C per block   */
    const long KB = 128;  /* reduction depth block */
    const long JB = 256;  /* columns of C per block */

    for (long t = 0; t < m * n; t++)
        C[t] = 0.0;

    for (long jj = 0; jj < n; jj += JB) {
        const long jn = (jj + JB <= n) ? JB : n - jj;
        for (long pp = 0; pp < p; pp += KB) {
            const long pn = (pp + KB <= p) ? KB : p - pp;
            for (long ii = 0; ii < m; ii += IB) {
                const long in = (ii + IB <= m) ? IB : m - ii;
                for (long i = ii; i < ii + in; i++) {
                    double *cr = C + i * n + jj;
                    const double *ar = A + i * p + pp;
                    for (long k = pp; k < pp + pn; k++) {
                        const double a = ar[k - pp];
                        const double *br = B + k * n + jj;
                        for (long j = 0; j < jn; j++)
                            cr[j] += a * br[j];
                    }
                }
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E = A * B : (ni x nk)(nk x nj) -> ni x nj */
    matmul(ni, nj, nk, E, A, B);
    /* F = C * D : (nj x nm)(nm x nl) -> nj x nl */
    matmul(nj, nl, nm, F, C, D);
    /* G = E * F : (ni x nj)(nj x nl) -> ni x nl */
    matmul(ni, nl, nj, G, E, F);
}
