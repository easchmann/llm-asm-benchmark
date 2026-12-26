/*
 * mm3 : G = (A * B) * (C * D)
 *
 * Row-major storage; element (i, j) of a matrix with c columns lives at
 * index i * c + j:
 *
 *   A : ni x nk   B : nk x nj   E : ni x nj   (scratch, contents unchecked)
 *   C : nj x nm   D : nm x nl   F : nj x nl   (scratch, contents unchecked)
 *   G : ni x nl                              (output)
 *
 * Nothing from the standard library is required.
 */

#define MM3_BI 32          /* rows of one output tile    */
#define MM3_BJ 64          /* columns of one output tile */

/*
 * out (p x r) = X (p x q) * Y (q x r), row-major; "out" is overwritten.
 *
 * Blocking keeps one tile of "out" resident in L1 (MM3_BI*MM3_BJ doubles)
 * while a single row of Y is streamed; that row is then immediately reused
 * by every row of the tile.  The innermost loop works on contiguous data for
 * both "out" and Y, so the compiler can vectorise it with FMA instructions.
 */
static inline void mm3_prod(long p, long q, long r,
                            double * restrict out,
                            const double * restrict X,
                            const double * restrict Y)
{
    long i0, j0, i1, j1, jlen;
    long i, j, k;

    for (i0 = 0; i0 < p; i0 += MM3_BI) {
        i1 = i0 + MM3_BI;
        if (i1 > p)
            i1 = p;

        for (j0 = 0; j0 < r; j0 += MM3_BJ) {
            j1 = j0 + MM3_BJ;
            if (j1 > r)
                j1 = r;
            jlen = j1 - j0;

            /* Start from zero inside the tile. */
            for (i = i0; i < i1; ++i) {
                double *o = out + i * r + j0;
                for (j = 0; j < jlen; ++j)
                    o[j] = 0.0;
            }

            /* out_tile += sum_k X(:, k) * Y(k, j0:j1) */
            for (k = 0; k < q; ++k) {
                const double *y = Y + k * r + j0;

                for (i = i0; i < i1; ++i) {
                    const double xv = X[i * q + k];
                    double *o = out + i * r + j0;

                    for (j = 0; j < jlen; ++j)
                        o[j] += xv * y[j];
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
    mm3_prod(ni, nk, nj, E, A, B);      /* E = A * B   (ni x nj) */
    mm3_prod(nj, nm, nl, F, C, D);      /* F = C * D   (nj x nl) */
    mm3_prod(ni, nj, nl, G, E, F);      /* G = E * F   (ni x nl) */
}
