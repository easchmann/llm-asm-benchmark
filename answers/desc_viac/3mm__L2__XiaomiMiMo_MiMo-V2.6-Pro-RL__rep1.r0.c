/*
 * mm3 :  G = (A * B) * (C * D)
 *
 *   A : ni x nk        B : nk x nj        C : nj x nm        D : nm x nl
 *   E : ni x nj  (scratch, holds A*B)     F : nj x nl (scratch, holds C*D)
 *   G : ni x nl  (output, holds (A*B)(C*D))
 *
 * All matrices are stored row-major: element (i,j) of a matrix with c columns
 * lives at index i*c + j.  E/F are scratch only, G is written in full, so its
 * incoming contents are ignored.  No arrays overlap.
 *
 * Strategy: each of the three rank-1-update style products keeps the inner
 * loop on the row of the destination, so the innermost access is unit stride
 * (vectorisable), and the destination row is held in the cache while the
 * second operand is streamed.  The destination rows are processed in small
 * blocks (MM3_BLK) so that the current block of destination rows stays cache
 * resident while the corresponding rows of the RHS are reused across the
 * block instead of being re-read for every single row.
 */

#define MM3_BLK 32L

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *restrict E, const double *restrict A, const double *restrict B,
         double *restrict F, const double *restrict C, const double *restrict D,
         double *restrict G)
{
    long i, j, k, p, r, l, i0, i1, p0, p1;

    /* ---------------- E = A * B   (ni x nk) * (nk x nj) ----------- */
    for (i0 = 0; i0 < ni; i0 += MM3_BLK) {
        i1 = i0 + MM3_BLK;
        if (i1 > ni) i1 = ni;

        /* zero the block of result rows */
        for (i = i0; i < i1; ++i) {
            double *e = E + i * nj;
            for (j = 0; j < nj; ++j)
                e[j] = 0.0;
        }

        for (k = 0; k < nk; ++k) {
            const double *br = B + k * nj;
            for (i = i0; i < i1; ++i) {
                const double aik = A[i * nk + k];
                double *e = E + i * nj;
                for (j = 0; j < nj; ++j)
                    e[j] += aik * br[j];
            }
        }
    }

    /* ---------------- F = C * D   (nj x nm) * (nm x nl) ----------- */
    for (p0 = 0; p0 < nj; p0 += MM3_BLK) {
        p1 = p0 + MM3_BLK;
        if (p1 > nj) p1 = nj;

        /* zero the block of result rows */
        for (p = p0; p < p1; ++p) {
            double *f = F + p * nl;
            for (l = 0; l < nl; ++l)
                f[l] = 0.0;
        }

        for (r = 0; r < nm; ++r) {
            const double *dr = D + r * nl;
            for (p = p0; p < p1; ++p) {
                const double cpr = C[p * nm + r];
                double *f = F + p * nl;
                for (l = 0; l < nl; ++l)
                    f[l] += cpr * dr[l];
            }
        }
    }

    /* ---------------- G = E * F   (ni x nj) * (nj x nl) ----------- */
    for (i0 = 0; i0 < ni; i0 += MM3_BLK) {
        i1 = i0 + MM3_BLK;
        if (i1 > ni) i1 = ni;

        /* zero the block of result rows */
        for (i = i0; i < i1; ++i) {
            double *g = G + i * nl;
            for (l = 0; l < nl; ++l)
                g[l] = 0.0;
        }

        for (p = 0; p < nj; ++p) {
            const double *fr = F + p * nl;
            for (i = i0; i < i1; ++i) {
                const double eip = E[i * nj + p];
                double *g = G + i * nl;
                for (l = 0; l < nl; ++l)
                    g[l] += eip * fr[l];
            }
        }
    }
}
