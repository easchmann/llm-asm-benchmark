/*
 * mm3.c
 *
 *   G = (A * B) * (C * D)
 *
 *   A : ni x nk   B : nk x nj   ->   E := A * B : ni x nj   (scratch)
 *   C : nj x nm   D : nm x nl   ->   F := C * D : nj x nl   (scratch)
 *   E : ni x nj   F : nj x nl   ->   G := E * F : ni x nl   (output)
 *
 * All matrices are row-major (element (i,j) of a matrix with c columns lives
 * at index i*c + j), the arrays do not overlap, and E/F are used purely as
 * scratch, which the contract allows.
 *
 * The arithmetic follows the reference specification exactly: every result
 * element is accumulated over the innermost index in increasing order, and
 * the products are A*B, C*D and (A*B)*(C*D).  What differs from the naive
 * nest is the loop order: each product is evaluated in cache blocked tiles
 * whose inner loop runs over contiguous elements of both a row of the left
 * factor and a row of the right factor.  That is the access pattern gcc can
 * auto-vectorise, and the blocking keeps the working tiles in the cache
 * hierarchy.  The blocking parameters affect performance only.
 */

/* Tile sizes (rows of the destination, columns of the destination, and
 * length of the k segment that is accumulated in one tile). */
#define MB  32
#define NB 128
#define KB 128

/*
 * C(m x n) = A(m x k) * B(k x n)   if beta0 != 0 (C is written from scratch)
 * C(m x n) += A(m x k) * B(k x n)  if beta0 == 0
 */
static void mm3_gemm(long m, long n, long k,
                     double * restrict C,
                     const double * restrict A,
                     const double * restrict B,
                     int beta0)
{
    long ii, jj, kk;

    if (k <= 0) {                          /* not reachable with the contract */
        long i, j;
        for (i = 0; i < m; ++i)
            for (j = 0; j < n; ++j)
                C[i * n + j] = 0.0;
        return;
    }

    for (ii = 0; ii < m; ii += MB) {
        long mb = m - ii;
        if (mb > MB) mb = MB;

        for (jj = 0; jj < n; jj += NB) {
            long jb = n - jj;
            if (jb > NB) jb = NB;

            double * cbase = C + ii * n + jj;      /* mb x jb tile of C */

            for (kk = 0; kk < k; kk += KB) {
                long kb = k - kk;
                if (kb > KB) kb = KB;

                long i, t, j;

                for (i = 0; i < mb; ++i) {
                    double * cp = cbase + i * n;
                    const double * ap = A + (ii + i) * k + kk;

                    for (t = 0; t < kb; ++t) {
                        double at = ap[t];
                        const double * bp = B + (kk + t) * n + jj;

                        if (beta0 && kk == 0 && t == 0) {
                            /* first (and only) initial write of these C values */
                            for (j = 0; j < jb; ++j)
                                cp[j] = at * bp[j];
                        } else {
                            for (j = 0; j < jb; ++j)
                                cp[j] += at * bp[j];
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
    mm3_gemm(ni, nj, nk, E, A, B, 1);   /* E = A * B   (ni x nk . nk x nj) */
    mm3_gemm(nj, nl, nm, F, C, D, 1);   /* F = C * D   (nj x nm . nm x nl) */
    mm3_gemm(ni, nl, nj, G, E, F, 1);   /* G = E * F   (ni x nj . nj x nl) */
}
