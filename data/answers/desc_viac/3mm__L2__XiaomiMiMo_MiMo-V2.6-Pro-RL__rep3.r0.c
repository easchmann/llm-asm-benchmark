/*  G = (A B)(C D)
 *
 *  A: ni x nk,  B: nk x nj   ->  E (scratch): ni x nj
 *  C: nj x nm,  D: nm x nl   ->  F (scratch): nj x nl
 *  G: ni x nl = E F
 *
 *  All matrices are stored row-major (element (i,j) lives at i*cols + j).
 *  E and F are used strictly as scratch, G is written completely.
 */

#define BLK_M 32          /* rows of a C tile      */
#define BLK_N 96          /* columns of a C tile   */
#define BLK_K 128         /* inner dimension block */

/*  C (m x n) = A (m x k) * B (k x n), all row-major,      */
/*  A, B, C mutually non-overlapping.                        */
static void mm_product(long m, long k, long n,
                       double *restrict C,
                       const double *restrict A,
                       const double *restrict B)
{
    long i, j, p;
    long i0, j0, p0;

    /*  Clear C once so that the blocked loop below can simply add.
        Summation then proceeds in exactly the natural order
        (inner index increasing) of a naive triple loop.                    */
    for (i = 0; i < m; ++i) {
        double *cr = C + i * n;
        for (j = 0; j < n; ++j) {
            cr[j] = 0.0;
        }
    }

    for (i0 = 0; i0 < m; i0 += BLK_M) {
        long i1 = i0 + BLK_M;
        if (i1 > m) i1 = m;

        for (j0 = 0; j0 < n; j0 += BLK_N) {
            long j1 = j0 + BLK_N;
            long nc;
            if (j1 > n) j1 = n;
            nc = j1 - j0;

            for (p0 = 0; p0 < k; p0 += BLK_K) {
                long p1 = p0 + BLK_K;
                if (p1 > k) p1 = k;

                for (i = i0; i < i1; ++i) {
                    const double *ar = A + i * k;       /* row i of A      */
                    double *cr = C + i * n + j0;        /* row i of C tile */

                    for (p = p0; p < p1; ++p) {
                        const double *br = B + p * n + j0;  /* row p of B  */
                        double ap = ar[p];

                        for (j = 0; j < nc; ++j) {
                            cr[j] += ap * br[j];
                        }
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
    mm_product(ni, nk, nj, E, A, B);   /* E = A B   (ni x nj) */
    mm_product(nj, nm, nl, F, C, D);   /* F = C D   (nj x nl) */
    mm_product(ni, nj, nl, G, E, F);   /* G = E F   (ni x nl) */
}
