/*
 * mm2 :  D <- beta * D + alpha * ((A * B) * C)
 *
 *   A : ni x nk,  B : nk x nj,  C : nj x nl,  D : ni x nl,  tmp : ni x nj
 *   All stored row-major: M(i, j) at index i * ncols + j (unsigned long.
 *   offsets used to avoid any index-arithmetic overflow on huge sizes).
 *
 *   Work is done as:
 *        tmp = A * B
 *        tmp = alpha * tmp
 *        D   = beta * D
 *        D  += tmp * C
 *   with simple cache blocking; the innermost loops run over contiguous
 *   elements (the column index of the row-major rows), so a normal
 *   optimizing compiler vectorizes them without any intrinsics.
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B, const double *C, double *D)
{
    const long IB = 16;          /* rows of a working block            */
    long i, j, k, l, i0, i1;

    /* ------------------------------------------------------------------ *
     *  1) tmp = A * B                                                     *
     * ------------------------------------------------------------------ */
    for (i = 0; i < ni; ++i) {
        double *tr = tmp + (unsigned long)i * (unsigned long)nj;
        for (j = 0; j < nj; ++j)
            tr[j] = 0.0;
    }

    for (i0 = 0; i0 < ni; i0 += IB) {
        i1 = i0 + IB;
        if (i1 > ni)
            i1 = ni;

        for (k = 0; k < nk; ++k) {
            const double *brow = B + (unsigned long)k * (unsigned long)nj;

            for (i = i0; i < i1; ++i) {
                double a = A[(unsigned long)i * (unsigned long)nk + (unsigned long)k];
                double *tr = tmp + (unsigned long)i * (unsigned long)nj;

                for (j = 0; j < nj; ++j)
                    tr[j] += a * brow[j];
            }
        }
    }

    /* ------------------------------------------------------------------ *
     *  2) tmp = alpha * tmp                                               *
     * ------------------------------------------------------------------ */
    for (i = 0; i < ni; ++i) {
        double *tr = tmp + (unsigned long)i * (unsigned long)nj;
        for (j = 0; j < nj; ++j)
            tr[j] *= alpha;
    }

    /* ------------------------------------------------------------------ *
     *  3) D = beta * D                                                    *
     * ------------------------------------------------------------------ */
    for (i = 0; i < ni; ++i) {
        double *dr = D + (unsigned long)i * (unsigned long)nl;
        for (l = 0; l < nl; ++l)
            dr[l] *= beta;
    }

    /* ------------------------------------------------------------------ *
     *  4) D += tmp * C                                                    *
     * ------------------------------------------------------------------ */
    for (i0 = 0; i0 < ni; i0 += IB) {
        i1 = i0 + IB;
        if (i1 > ni)
            i1 = ni;

        for (j = 0; j < nj; ++j) {
            const double *crow = C + (unsigned long)j * (unsigned long)nl;

            for (i = i0; i < i1; ++i) {
                double t = tmp[(unsigned long)i * (unsigned long)nj + (unsigned long)j];
                double *dr = D + (unsigned long)i * (unsigned long)nl;

                for (l = 0; l < nl; ++l)
                    dr[l] += t * crow[l];
            }
        }
    }
}
