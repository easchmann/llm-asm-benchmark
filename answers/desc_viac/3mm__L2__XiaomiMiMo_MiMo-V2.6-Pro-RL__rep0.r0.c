/*  mm3 :  G = (A * B)(C * D)
 *
 *  Row-major storage (element (i,j) of a matrix with c columns is at i*c + j):
 *
 *      A : ni x nk   B : nk x nj   C : nj x nm   D : nm x nl
 *      E : ni x nj (scratch)   F : nj x nl (scratch)   G : ni x nl (output)
 *
 *  Only the sequential, portable subset of C11 is used; no headers are needed
 *  (index arithmetic is done with `long`, which is 64-bit on x86-64 Linux).
 */

/*
 *  Z (n x m) = X (n x p) * Y (p x m),  all row-major.
 *
 *  Blocking keeps the current output tile and the matching slice of Y in the
 *  L1 cache; the innermost loop over contiguous columns is a plain
 *  element-wise update, so it vectorises automatically under -O2/-O3 without
 *  any SIMD intrinsics.  The contracted index `r` is accumulated in increasing
 *  order, exactly as a naive triple loop would do.
 */
static void matmul(long n, long p, long m,
                   double * restrict Z,
                   const double * restrict X,
                   const double * restrict Y)
{
    const long BI = 16;    /* output rows per tile                  */
    const long BJ = 128;   /* output columns per tile (contiguous)  */

    long i0, j0, i, j, r;

    for (i0 = 0; i0 < n; i0 += BI) {
        const long i1 = (i0 + BI < n) ? i0 + BI : n;

        for (j0 = 0; j0 < m; j0 += BJ) {
            const long j1 = (j0 + BJ < m) ? j0 + BJ : m;
            const long wj = j1 - j0;

            /* the output block starts out undefined: clear it */
            for (i = i0; i < i1; ++i) {
                double * Zi = Z + i * m + j0;
                for (j = 0; j < wj; ++j) {
                    Zi[j] = 0.0;
                }
            }

            /* accumulate along the contracted dimension */
            for (r = 0; r < p; ++r) {
                const double * Yr = Y + r * m + j0;
                for (i = i0; i < i1; ++i) {
                    const double xr = X[i * p + r];
                    double * Zi = Z + i * m + j0;
                    for (j = 0; j < wj; ++j) {
                        Zi[j] += xr * Yr[j];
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
    /* E = A * B :  (ni x nk) * (nk x nj) -> ni x nj */
    matmul(ni, nk, nj, E, A, B);

    /* F = C * D :  (nj x nm) * (nm x nl) -> nj x nl */
    matmul(nj, nm, nl, F, C, D);

    /* G = E * F :  (ni x nj) * (nj x nl) -> ni x nl */
    matmul(ni, nj, nl, G, E, F);
}
