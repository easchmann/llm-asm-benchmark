/*
 * mm3:  G = (A * B) * (C * D)
 *
 *   A : ni x nk     B : nk x nj     E = A*B : ni x nj
 *   C : nj x nm     D : nm x nl     F = C*D : nj x nl
 *   E : ni x nj     F : nj x nl     G = E*F : ni x nl
 *
 * All matrices are stored row-major: element (i,j) of a c-column matrix is
 * at index i*c + j.  E and F are used as scratch space; only G is meaningful.
 */

#define MB 32   /* output rows per cache tile   */
#define NB 64   /* output columns per cache tile */

/*
 * out (m x n) = x (m x k) * z (k x n), row-major.
 *
 * The product is accumulated as a sequence of rank-1 updates of the p-th
 * rows of x and z, with p running from 0 to k-1 in order.  Thus each output
 * element is formed by exactly the same sequence of floating-point additions
 * as a plain "for (p = 0; p < k; ++p) s += x[i][p] * z[p][j]" dot product.
 */
static void gemm(double * restrict out,
                 const double * restrict x,
                 const double * restrict z,
                 long m, long k, long n)
{
    long i0, j0, i, j, p;

    for (i0 = 0; i0 < m; i0 += MB) {
        long mi = m - i0;
        if (mi > MB) mi = MB;

        for (j0 = 0; j0 < n; j0 += NB) {
            long nj = n - j0;
            if (nj > NB) nj = NB;

            /* start the output tile from zero */
            for (i = 0; i < mi; ++i) {
                double * restrict o = out + (i0 + i) * n + j0;
                for (j = 0; j < nj; ++j) {
                    o[j] = 0.0;
                }
            }

            /* rank-1 updates, p increasing */
            for (p = 0; p < k; ++p) {
                const double * restrict zr = z + p * n + j0;

                for (i = 0; i < mi; ++i) {
                    double xv = x[(i0 + i) * k + p];
                    double * restrict o = out + (i0 + i) * n + j0;

                    for (j = 0; j < nj; ++j) {
                        o[j] += xv * zr[j];
                    }
                }
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D, double *G)
{
    gemm(E, A, B, ni, nk, nj);   /* E (ni x nj) = A (ni x nk) * B (nk x nj) */
    gemm(F, C, D, nj, nm, nl);   /* F (nj x nl) = C (nj x nm) * D (nm x nl) */
    gemm(G, E, F, ni, nj, nl);   /* G (ni x nl) = E (ni x nj) * F (nj x nl) */
}
