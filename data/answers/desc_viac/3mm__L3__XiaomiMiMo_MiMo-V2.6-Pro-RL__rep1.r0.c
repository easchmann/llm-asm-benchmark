/*
 * mm3 : G = (A*B) * (C*D)
 *
 *   A : ni x nk          B : nk x nj        E : ni x nj   (E = A*B)
 *   C : nj x nm          D : nm x nl        F : nj x nl   (F = C*D)
 *   E : ni x nj          F : nj x nl        G : ni x nl   (G = E*F)
 *
 * All matrices are stored row-major: element (i,j) of a matrix with c
 * columns lives at index i*c + j.
 *
 * The three products are all of the same form (C = A*B, row major, unit
 * stride inner loops), so a single cache-blocked kernel performs them all.
 * The kernel
 *   - works in blocks so that the destination block and the matching block
 *     of the right-hand operand are reused while still resident in cache,
 *   - keeps the innermost loop perfectly unit stride on both operands and on
 *     the accumulator, so the compiler can auto-vectorise it,
 *   - clears each destination block while it is still hot in cache instead
 *     of pre-clearing the whole destination up front.
 */

/* Cache blocking parameters (units = matrix elements).
 * BLKI x BLKJ elements of the destination and BLKK x BLKJ elements of the
 * right-hand operand are the live working set of the inner loops.          */
#define BLKI 8      /* rows of the destination handled at a time            */
#define BLKK 64     /* inner (contraction) dimension block                  */
#define BLKJ 128    /* columns of the destination handled at a time         */

/*  C(m x n) = A(m x p) * B(p x n), all row-major.
 *  C is fully written (its incoming contents are ignored).                 */
static void gemm(long m, long p, long n,
                 double * restrict C,
                 const double * restrict A,
                 const double * restrict B)
{
    long i, j, k;

    for (long i0 = 0; i0 < m; i0 += BLKI)
    {
        long i1 = i0 + BLKI;
        if (i1 > m) i1 = m;

        for (long j0 = 0; j0 < n; j0 += BLKJ)
        {
            long j1 = j0 + BLKJ;
            if (j1 > n) j1 = n;
            long js = j1 - j0;

            /* Zero the (i0:i1, j0:j1) block of C while it is (about to be)
             * cache resident, before accumulating into it.                 */
            for (i = i0; i < i1; ++i)
            {
                double *cr = C + i * n + j0;
                for (j = 0; j < js; ++j)
                    cr[j] = 0.0;
            }

            for (long k0 = 0; k0 < p; k0 += BLKK)
            {
                long k1 = k0 + BLKK;
                if (k1 > p) k1 = p;
                long ks = k1 - k0;

                for (i = i0; i < i1; ++i)
                {
                    const double *ar = A + i * p + k0;
                    const double *br = B + k0 * n + j0;
                    double       *cr = C + i * n + j0;

                    for (k = 0; k < ks; ++k)
                    {
                        double a = ar[k];

                        for (j = 0; j < js; ++j)
                            cr[j] += a * br[j];

                        br += n;             /* next row of B */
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
    gemm(ni, nk, nj, E, A, B);   /* E (ni x nj) = A (ni x nk) * B (nk x nj) */
    gemm(nj, nm, nl, F, C, D);   /* F (nj x nl) = C (nj x nm) * D (nm x nl) */
    gemm(ni, nj, nl, G, E, F);   /* G (ni x nl) = E (ni x nj) * F (nj x nl) */
}
