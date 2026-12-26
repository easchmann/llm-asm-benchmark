/*
 * mm3.c
 *
 *   G = (A * B) * (C * D)
 *
 *   A : ni x nk   B : nk x nj    ->  E = A*B  : ni x nj
 *   C : nj x nm   D : nm x nl    ->  F = C*D  : nj x nl
 *   E : ni x nj   F : nj x nl    ->  G = E*F  : ni x nl
 *
 * All matrices are stored row-major: element (i,j) of a matrix with `c`
 * columns is at index i*c + j.
 *
 * The three products are computed with a cache blocked kernel:
 *
 *      C(m x n) += A(m x k) * B(k x x n)     (C pre-zeroed)
 *
 * Loop order is ii -> jj -> kk -> i -> k -> j so that the tile of C
 * stays hot in L1, B is streamed row-wise and the inner loop is a
 * contiguous vectorisable update.  The accumulation over the shared
 * dimension is always performed in increasing index order, exactly as
 * in a plain dot-product formulation.
 */

/* tile sizes:  C tile = 4 x 256 doubles = 8 KiB (L1 friendly) */
#define TI 4
#define TK 64
#define TJ 256

static void clear_array(double *p, long count)
{
    long i;
    for (i = 0; i < count; ++i)
        p[i] = 0.0;
}

/*
 * C(m x n) += A(m x k) * B(k x n)
 *
 * C must have been zeroed before the first call.  The buffers do not
 * overlap, which is what the restrict qualifiers promise.
 */
static void madd(double * __restrict C,
                 const double * __restrict A,
                 const double * __restrict B,
                 long m, long n, long k)
{
    long ii, jj, kk;

    for (ii = 0; ii < m; ii += TI) {
        long iend = ii + TI;
        if (iend > m)
            iend = m;

        for (jj = 0; jj < n; jj += TJ) {
            long jend = jj + TJ;
            if (jend > n)
                jend = n;
            long jlen = jend - jj;

            for (kk = 0; kk < k; kk += TK) {
                long kend = kk + TK;
                if (kend > k)
                    kend = k;

                long i = ii;

                /* four rows of C updated together: one load of B feeds
                 * four multiply-adds */
                for (; i + 4 <= iend; i += 4) {
                    double *c0 = C + (i + 0) * n + jj;
                    double *c1 = C + (i + 1) * n + jj;
                    double *c2 = C + (i + 2) * n + jj;
                    double *c3 = C + (i + 3) * n + jj;

                    const double *a0p = A + (i + 0) * k;
                    const double *a1p = A + (i + 1) * k;
                    const double *a2p = A + (i + 2) * k;
                    const double *a3p = A + (i + 3) * k;

                    long r;
                    for (r = kk; r < kend; ++r) {
                        const double *bp = B + r * n + jj;
                        double a0 = a0p[r];
                        double a1 = a1p[r];
                        double a2 = a2p[r];
                        double a3 = a3p[r];
                        long j;
                        for (j = 0; j < jlen; ++j) {
                            double b = bp[j];
                            c0[j] += a0 * b;
                            c1[j] += a1 * b;
                            c2[j] += a2 * b;
                            c3[j] += a3 * b;
                        }
                    }
                }

                /* remaining (1..3) rows of the i-tile */
                for (; i < iend; ++i) {
                    double *c0 = C + i * n + jj;
                    const double *a0p = A + i * k;
                    long r;
                    for (r = kk; r < kend; ++r) {
                        const double *bp = B + r * n + jj;
                        double a0 = a0p[r];
                        long j;
                        for (j = 0; j < jlen; ++j)
                            c0[j] += a0 * bp[j];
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
    /* the products are accumulated, so clear the targets first */
    clear_array(E, ni * nj);
    clear_array(F, nj * nl);
    clear_array(G, ni * nl);

    madd(E, A, B, ni, nj, nk);      /* E = A * B  (ni x nj) */
    madd(F, C, D, nj, nl, nm);      /* F = C * D  (nj x nl) */
    madd(G, E, F, ni, nl, nj);      /* G = E * F  (ni x nl) */
}
