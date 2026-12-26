/* mm2.c
 *
 *     tmp = alpha * (A * B)        /* A: ni x nk, B: nk x nj, tmp: ni x nj */
 *     D   = beta * D + tmp * C     /* tmp: ni x nj, C: nj x nl, D: ni x nl */
 *
 * All matrices are stored row-major: element (r, c) of a matrix with cc
 * columns sits at index r*cc + c.
 *
 * Both products are done with cache blocking: every tile of B (resp. C) leaves
 * the last level of cache only once for every tile of rows of the result.  All
 * inner loops are plain update loops over the leading dimension of the result
 * (no reductions), so gcc can vectorise them without reassociation, and the
 * contraction dimension is always traversed in increasing order so that the
 * sums are formed in the order given in the specification.
 */

#define MM_IB  8     /* rows of the output serviced together   */
#define MM_JB  256   /* columns of one tile of the output      */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B, const double *C, double *D)
{
    double * restrict t = tmp;
    const double * restrict a = A;
    const double * restrict b = B;
    const double * restrict c = C;
    double * restrict d = D;

    long i0, i1, j0, j1, i, k;
    unsigned long j, w;

    /* ---------------- tmp = alpha * (A * B) ---------------- */
    for (i0 = 0; i0 < ni; i0 += MM_IB) {
        i1 = i0 + MM_IB;
        if (i1 > ni) i1 = ni;

        for (j0 = 0; j0 < nj; j0 += MM_JB) {
            j1 = j0 + MM_JB;
            if (j1 > nj) j1 = nj;
            w = (unsigned long)(j1 - j0);

            /* k = 0 seeds this tile of tmp. */
            {
                const double *b0 = b + (unsigned long)j0;
                for (i = i0; i < i1; ++i) {
                    const double ai = a[(unsigned long)i * (unsigned long)nk];
                    double *ti = t + (unsigned long)i * (unsigned long)nj + (unsigned long)j0;
                    for (j = 0; j < w; ++j) ti[j] = ai * b0[j];
                }
            }

            for (k = 1; k < nk; ++k) {
                const double *bk = b + (unsigned long)k * (unsigned long)nj + (unsigned long)j0;
                for (i = i0; i < i1; ++i) {
                    const double ai = a[(unsigned long)i * (unsigned long)nk + (unsigned long)k];
                    double *ti = t + (unsigned long)i * (unsigned long)nj + (unsigned long)j0;
                    for (j = 0; j < w; ++j) ti[j] += ai * bk[j];
                }
            }

            if (alpha != 1.0) {
                for (i = i0; i < i1; ++i) {
                    double *ti = t + (unsigned long)i * (unsigned long)nj + (unsigned long)j0;
                    for (j = 0; j < w; ++j) ti[j] *= alpha;
                }
            }
        }
    }

    /* ---------------- D = beta * D + tmp * C ---------------- */
    for (i0 = 0; i0 < ni; i0 += MM_IB) {
        i1 = i0 + MM_IB;
        if (i1 > ni) i1 = ni;

        for (j0 = 0; j0 < nl; j0 += MM_JB) {
            j1 = j0 + MM_JB;
            if (j1 > nl) j1 = nl;
            w = (unsigned long)(j1 - j0);

            if (beta == 0.0) {
                for (i = i0; i < i1; ++i) {
                    double *di = d + (unsigned long)i * (unsigned long)nl + (unsigned long)j0;
                    for (j = 0; j < w; ++j) di[j] = 0.0;
                }
            } else if (beta != 1.0) {
                for (i = i0; i < i1; ++i) {
                    double *di = d + (unsigned long)i * (unsigned long)nl + (unsigned long)j0;
                    for (j = 0; j < w; ++j) di[j] *= beta;
                }
            }

            for (k = 0; k < nj; ++k) {
                const double *ck = c + (unsigned long)k * (unsigned long)nl + (unsigned long)j0;
                for (i = i0; i < i1; ++i) {
                    const double s = t[(unsigned long)i * (unsigned long)nj + (unsigned long)k];
                    double *di = d + (unsigned long)i * (unsigned long)nl + (unsigned long)j0;
                    for (j = 0; j < w; ++j) di[j] += s * ck[j];
                }
            }
        }
    }
}
