/*
 * mm2 - D = beta * D + (alpha * A * B) * C
 *
 *   tmp(ni x nj) = alpha * (A(ni x nk) * B(nk x nj))
 *   D  (ni x nl) = beta * D + tmp * C(nj x nl)
 *
 * All matrices are row major: element (i, j) lives at [i * cols + j].
 *
 * Implementation notes
 * --------------------
 * The arithmetic is identical to the literal triple loop, but the order of
 * work is cache blocked:
 *
 *  1. A block of BI rows of tmp is produced first and consumed immediately
 *     for the same rows of D, so those rows never have to survive the whole
 *     first product in a distant cache level.
 *  2. Every innermost loop runs over a contiguous row-major slice, so the
 *     compiler can turn it into vector FMAs (the pointers are restrict
 *     qualified because the caller guarantees that no two arrays overlap).
 *  3. A tmp/D tile of BI x BJ (resp. BI x BL) plus one row segment of B (or
 *     C) stays in L1 while the segment is reused for all BI rows, which
 *     amortises the traffic on B and C over the largest possible reuse.
 *  4. alpha is folded into A (one multiply per (i, k) instead of one per
 *     (i, j, k)) and beta is fused into the first pass over D, so no extra
 *     sweep of the tiles is needed.
 *
 * tmp is scratch only; its final contents are irrelevant.
 */

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    double       * restrict T  = tmp;
    const double * restrict AA = A;
    const double * restrict BB = B;
    const double * restrict CC = C;
    double       * restrict DD = D;

    const long BI = 48;   /* rows of the tiles                            */
    const long BJ = 48;   /* columns of a tmp tile  (BI*BJ*8 stays in L1) */
    const long BL = 48;   /* columns of a D tile    (BI*BL*8 stays in L1) */

    for (long ii = 0; ii < ni; ii += BI) {
        const long iend = (ii + BI <= ni) ? ii + BI : ni;

        /* ---------------- tmp[ii:iend, :] = alpha * A[ii:iend, :] * B ---------------- */
        for (long jj = 0; jj < nj; jj += BJ) {
            const long jend = (jj + BJ <= nj) ? jj + BJ : nj;
            const long jl   = jend - jj;

            /* clear the tile rows */
            for (long i = ii; i < iend; i++) {
                double * restrict t = T + i*nj + jj;
                for (long j = 0; j < jl; j++)
                    t[j] = 0.0;
            }

            /* t[:, jj:jend] += (alpha * A[i,k]) * B[k, jj:jend] */
            for (long k = 0; k < nk; k++) {
                const double * restrict brow = BB + k*nj + jj;

                if (k + 4 < nk)
                    __builtin_prefetch(BB + (k + 4)*nj + jj, 0, 3);

                for (long i = ii; i < iend; i++) {
                    const double s = alpha * AA[i*nk + k];
                    double * restrict t = T + i*nj + jj;
                    for (long j = 0; j < jl; j++)
                        t[j] += s * brow[j];
                }
            }
        }

        /* ---------------- D[ii:iend, :] = beta * D + tmp[ii:iend, :] * C ---------------- */
        for (long ll = 0; ll < nl; ll += BL) {
            const long lend = (ll + BL <= nl) ? ll + BL : nl;
            const long ln   = lend - ll;

            if (nj == 0) {            /* sizes are >= 1 by contract; kept for safety */
                for (long i = ii; i < iend; i++) {
                    double * restrict d = DD + i*nl + ll;
                    for (long l = 0; l < ln; l++)
                        d[l] *= beta;
                }
                continue;
            }

            for (long k = 0; k < nj; k++) {
                const double * restrict crow = CC + k*nl + ll;

                if (k + 4 < nj)
                    __builtin_prefetch(CC + (k + 4)*nl + ll, 0, 3);

                if (k == 0) {
                    /* first pass scales D by beta at the same time */
                    for (long i = ii; i < iend; i++) {
                        const double s = T[i*nj + k];
                        double * restrict d = DD + i*nl + ll;
                        for (long l = 0; l < ln; l++)
                            d[l] = beta * d[l] + s * crow[l];
                    }
                } else {
                    for (long i = ii; i < iend; i++) {
                        const double s = T[i*nj + k];
                        double * restrict d = DD + i*nl + ll;
                        for (long l = 0; l < ln; l++)
                            d[l] += s * crow[l];
                    }
                }
            }
        }
    }
}
