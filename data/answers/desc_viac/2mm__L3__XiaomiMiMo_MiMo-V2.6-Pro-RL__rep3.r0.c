/*
 * mm2 --  D := beta * D + alpha * (A * B) * C
 *
 * Memory layout (row major):
 *   A   : ni x nk        element (i,k) at A[i*nk + k]
 *   B   : nk x nj        element (k,j) at B[k*nj + j]
 *   tmp : ni x nj        scratch for the intermediate product A*B
 *   C   : nj x nl        element (j,l) at C[j*nl + l]
 *   D   : ni x nl        element (i,l) at D[i*nl + l]  (input and output)
 *
 * The work is done in two blocked steps:
 *
 *   1. tmp := alpha * A * B
 *      For fixed (i,j) the terms are accumulated with k increasing, i.e. the
 *      result is exactly what a plain triple loop would compute.
 *   2. D   := D + tmp * C
 *      For fixed (i,l) the terms are accumulated with j increasing.
 *
 * Both steps are written in "axpy" form (the innermost loop runs with unit
 * stride) so gcc can vectorize them without help, and the macro tiles keep the
 * working sets within the cache hierarchy.  The five arrays are known not to
 * overlap, which is expressed with local restrict-qualified pointers (the
 * signature itself is left untouched).
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B, const double *C,
         double *D)
{
    /* local aliases: the five arrays never overlap */
    double *restrict t = tmp;
    double *restrict d = D;
    const double *restrict a = A;
    const double *restrict b = B;
    const double *restrict c = C;

    /* macro tile sizes */
    const long MI = 32;    /* rows of A/tmp/D handled together      */
    const long NJ = 64;    /* cols of B/tmp handled together        */
    const long KB = 256;   /* k dimension per sweep                 */
    const long NL = 64;    /* cols of C/D handled together          */

    long i, j, k, l;

    /* ---- D := beta * D ---------------------------------------------- */
    if (beta == 0.0) {
        long nd = ni * nl;
        for (i = 0; i < nd; ++i) {
            d[i] = 0.0;
        }
    } else if (beta != 1.0) {
        long nd = ni * nl;
        for (i = 0; i < nd; ++i) {
            d[i] *= beta;
        }
    }

    /* ---- tmp := alpha * A * B --------------------------------------- */
    for (long i0 = 0; i0 < ni; i0 += MI) {
        long ie = i0 + MI;
        if (ie > ni) {
            ie = ni;
        }
        for (long j0 = 0; j0 < nj; j0 += NJ) {
            long je = j0 + NJ;
            if (je > nj) {
                je = nj;
            }
            long wj = je - j0;

            /* clear the current tile of tmp */
            for (i = i0; i < ie; ++i) {
                double *trow = t + i * nj + j0;
                for (j = 0; j < wj; ++j) {
                    trow[j] = 0.0;
                }
            }

            for (long k0 = 0; k0 < nk; k0 += KB) {
                long ke = k0 + KB;
                if (ke > nk) {
                    ke = nk;
                }
                for (k = k0; k < ke; ++k) {
                    const double *brow = b + k * nj + j0;
                    for (i = i0; i < ie; ++i) {
                        double av = alpha * a[i * nk + k];
                        double *trow = t + i * nj + j0;
                        for (j = 0; j < wj; ++j) {
                            trow[j] += av * brow[j];
                        }
                    }
                }
            }
        }
    }

    /* ---- D := D + tmp * C ------------------------------------------- */
    for (long i0 = 0; i0 < ni; i0 += MI) {
        long ie = i0 + MI;
        if (ie > ni) {
            ie = ni;
        }
        for (long l0 = 0; l0 < nl; l0 += NL) {
            long le = l0 + NL;
            if (le > nl) {
                le = nl;
            }
            long wl = le - l0;

            for (j = 0; j < nj; ++j) {
                const double *crow = c + j * nl + l0;
                for (i = i0; i < ie; ++i) {
                    double tv = t[i * nj + j];
                    double *drow = d + i * nl + l0;
                    for (l = 0; l < wl; ++l) {
                        drow[l] += tv * crow[l];
                    }
                }
            }
        }
    }
}
