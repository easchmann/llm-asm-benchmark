/* mm2: D = alpha * A * B * C + beta * D
 *
 * A:  ni x nk   B: nk x nj   C: nj x nl   D: ni x nl
 * tmp: ni x nj (scratch)
 * All matrices are row-major: element (i, j) of a matrix with c columns is
 * at index i*c + j.  No arrays overlap.
 *
 * Strategy:
 *   1) tmp = alpha * (A * B)
 *   2) D   = tmp * C + beta * D
 *
 * Both products are computed in tiles.  A small stack buffer holds a
 * BI x BJ (and BI x BL) tile of the running dot products, so each row of B
 * (resp. C) is streamed from memory only once per tile instead of once per
 * row of the result.  The reduction order over k (resp. j) for every output
 * element is strictly ascending, so the numerical result is identical to
 * that of the naive triple loop.
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B, const double *C,
         double *D)
{
    /* Blocking factors (BJ == BL so that one accumulator buffer of
       BI * BJ doubles is enough for both products). */
    const long BI = 16;
    const long BJ = 64;
    const long BL = 64;

    double acc[16 * 64];
    long i0, j0, l0;

    /* --------------------------------------------------------------
     * tmp = alpha * (A * B);   tmp is ni x nj
     * -------------------------------------------------------------- */
    for (i0 = 0; i0 < ni; i0 += BI) {
        long si = ni - i0;
        if (si > BI) si = BI;

        for (j0 = 0; j0 < nj; j0 += BJ) {
            long sj = nj - j0;
            if (sj > BJ) sj = BJ;

            long ii, jj, k;

            /* zero the tile accumulators */
            for (ii = 0; ii < si; ++ii) {
                double *row = acc + ii * BJ;
                for (jj = 0; jj < sj; ++jj) row[jj] = 0.0;
            }

            /* accumulate A * B over k in ascending order */
            for (k = 0; k < nk; ++k) {
                const double *b_row = B + k * nj + j0;
                for (ii = 0; ii < si; ++ii) {
                    double ak = A[(i0 + ii) * nk + k];
                    double *row = acc + ii * BJ;
                    for (jj = 0; jj < sj; ++jj) row[jj] += ak * b_row[jj];
                }
            }

            /* scale by alpha and write the tile into tmp */
            for (ii = 0; ii < si; ++ii) {
                double *t_row = tmp + (i0 + ii) * nj + j0;
                const double *row = acc + ii * BJ;
                for (jj = 0; jj < sj; ++jj) t_row[jj] = alpha * row[jj];
            }
        }
    }

    /* --------------------------------------------------------------
     * D = tmp * C + beta * D;   D is ni x nl
     * -------------------------------------------------------------- */
    for (i0 = 0; i0 < ni; i0 += BI) {
        long si = ni - i0;
        if (si > BI) si = BI;

        for (l0 = 0; l0 < nl; l0 += BL) {
            long sl = nl - l0;
            if (sl > BL) sl = BL;

            long ii, ll, j;

            /* zero the tile accumulators */
            for (ii = 0; ii < si; ++ii) {
                double *row = acc + ii * BL;
                for (ll = 0; ll < sl; ++ll) row[ll] = 0.0;
            }

            /* accumulate tmp * C over j in ascending order */
            for (j = 0; j < nj; ++j) {
                const double *c_row = C + j * nl + l0;
                for (ii = 0; ii < si; ++ii) {
                    double tj = tmp[(i0 + ii) * nj + j];
                    double *row = acc + ii * BL;
                    for (ll = 0; ll < sl; ++ll) row[ll] += tj * c_row[ll];
                }
            }

            /* fold in the scaled old contents of D */
            for (ii = 0; ii < si; ++ii) {
                double *d_row = D + (i0 + ii) * nl + l0;
                const double *row = acc + ii * BL;
                for (ll = 0; ll < sl; ++ll) d_row[ll] = beta * d_row[ll] + row[ll];
            }
        }
    }
}
