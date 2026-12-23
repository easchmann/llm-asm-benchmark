/*
 * syrk.c
 *
 * C := beta*C + alpha*A*A^T   (C is n x n, A is n x m, both row-major)
 * Only the lower triangle of C (j <= i) is updated in place.
 */

/*
 * Update a piece of one row of C:
 *
 *   ci[p] += alpha * <ai, A(j0+p,:)>,   p = 0 .. nj-1,  j0+p <= i
 *
 * (i.e. one row of A dotted with a block of nj consecutive rows of A).
 *
 * The work is done with four dot products in parallel, which keeps a few
 * independent accumulation chains alive and lets the whole k-loop stream
 * four contiguous rows of A (plus the shared row ai) with good hardware
 * prefetch behaviour.  Every element of ci is accumulated over k in strictly
 * increasing k order, exactly as the reference loop nest does.
 */
static inline void syrk_row_update(long m, double alpha,
                                   const double * restrict ai,
                                   const double * restrict aj, long lda,
                                   long nj,
                                   double * restrict ci)
{
    long p = 0;
    long k;

    for (; p + 4 <= nj; p += 4) {
        const double *a0 = aj + (unsigned long)(p + 0) * (unsigned long)lda;
        const double *a1 = aj + (unsigned long)(p + 1) * (unsigned long)lda;
        const double *a2 = aj + (unsigned long)(p + 2) * (unsigned long)lda;
        const double *a3 = aj + (unsigned long)(p + 3) * (unsigned long)lda;
        double *c = ci + p;
        double s0 = c[0], s1 = c[1], s2 = c[2], s3 = c[3];

        for (k = 0; k < m; ++k) {
            double t = alpha * ai[k];
            s0 += t * a0[k];
            s1 += t * a1[k];
            s2 += t * a2[k];
            s3 += t * a3[k];
        }

        c[0] = s0;
        c[1] = s1;
        c[2] = s2;
        c[3] = s3;
    }

    for (; p < nj; ++p) {
        const double *a = aj + (unsigned long)p * (unsigned long)lda;
        double s = ci[p];

        for (k = 0; k < m; ++k) {
            double t = alpha * ai[k];
            s += t * a[k];
        }

        ci[p] = s;
    }
}

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j, ib, i1, jb, j1, nb;

    /*
     * 1) scale the lower triangle of C by beta -- done once, before any
     *    accumulation, exactly like the reference loop nest.
     */
    for (i = 0; i < n; ++i) {
        double *ci = C + (unsigned long)i * (unsigned long)n;
        for (j = 0; j <= i; ++j) {
            ci[j] = beta * ci[j];
        }
    }

    /*
     * 2) blocked update.  A block of nb rows of A plus a block of nb rows of
     *    the matching part of A are touched at a time, so choose nb so that
     *    roughly 2*nb*m doubles fit in an mid level cache.
     */
    nb = 16384L / (m > 0 ? m : 1L);
    if (nb < 4) nb = 4;
    if (nb > 64) nb = 64;

    for (ib = 0; ib < n; ib += nb) {
        i1 = ib + nb;
        if (i1 > n) i1 = n;

        /* Rectangles strictly left of this block: there j < ib <= i. */
        for (jb = 0; jb < ib; jb += nb) {
            j1 = jb + nb;
            if (j1 > ib) j1 = ib;

            for (i = ib; i < i1; ++i) {
                const double *ai = A + (unsigned long)i * (unsigned long)m;
                double *ci = C + (unsigned long)i * (unsigned long)n + jb;
                syrk_row_update(m, alpha, ai,
                                A + (unsigned long)jb * (unsigned long)m,
                                m, j1 - jb, ci);
            }
        }

        /* Lower triangle of the diagonal block: ib <= j <= i < i1. */
        for (i = ib; i < i1; ++i) {
            const double *ai = A + (unsigned long)i * (unsigned long)m;
            double *ci = C + (unsigned long)i * (unsigned long)n + ib;
            syrk_row_update(m, alpha, ai,
                            A + (unsigned long)ib * (unsigned long)m,
                            m, i - ib + 1, ci);
        }
    }
}
