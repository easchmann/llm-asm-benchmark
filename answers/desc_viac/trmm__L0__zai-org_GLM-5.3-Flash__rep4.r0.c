/*
 * trmm: B[i][j] = alpha * (B[i][j] + sum_{k>i} A[k][i] * B[k][j])
 *
 * A is m x m unit lower triangular (only strictly-lower entries are used),
 * B is m x n, both row-major, B is overwritten in place.
 *
 * Strategy:
 *   - Rows of B are processed in blocks of TRMM_IB (=8) rows; columns are
 *     processed in chunks of TRMM_CB (=256) so the accumulators stay in L1.
 *   - For a row panel [ib, ib+8), the contributions of all rows k >= ib+8
 *     are folded into 8 accumulators while each B row below the panel is
 *     loaded exactly once, and the column strip A[k][ib..ib+7] is loaded
 *     contiguously (one cache line per k).
 *   - Contributions from rows inside the panel are applied in ascending k
 *     order so that every element accumulates its terms exactly in the
 *     same k-ascending order as the reference loops; rows are read while
 *     still holding their original values, and each row is scaled by alpha
 *     exactly once, after all of its terms have been added.
 */
#pragma GCC optimize ("O3", "tree-vectorize", "unroll-loops")

#define TRMM_IB 8    /* rows of B handled per panel */
#define TRMM_CB 256  /* columns of B handled per chunk */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const double *restrict Av = A;
    double *restrict Bv = B;
    const int no_scale = (alpha == 1.0);

    if (m < 1 || n < 1)
        return;

    for (long jc = 0; jc < n; jc += TRMM_CB) {
        const long w = (n - jc < TRMM_CB) ? n - jc : TRMM_CB;

        /* ---- full 8-row panels ---- */
        long ib = 0;
        for (; ib + TRMM_IB <= m; ib += TRMM_IB) {
            double acc[TRMM_IB][TRMM_CB];

            /* acc <- current values of the panel rows (still original) */
            for (long r = 0; r < TRMM_IB; r++) {
                const double *restrict src = Bv + (ib + r) * n + jc;
                double *restrict dst = acc[r];
                for (long j = 0; j < w; j++)
                    dst[j] = src[j];
            }

            /* contributions with k inside the panel:
               row ib+r receives terms with ib+r < k < ib+TRMM_IB,
               in ascending k order */
            for (long k = ib + 1; k < ib + TRMM_IB; k++) {
                const double *restrict bk = Bv + k * n + jc;
                for (long r = 0; r < k - ib; r++) {
                    const double a = Av[k * m + ib + r];
                    double *restrict ar = acc[r];
                    for (long j = 0; j < w; j++)
                        ar[j] += a * bk[j];
                }
            }

            /* contributions from all rows below the panel */
            for (long k = ib + TRMM_IB; k < m; k++) {
                const double *restrict bk = Bv + k * n + jc;
                const double *restrict ak = Av + k * m + ib;
                const double a0 = ak[0];
                const double a1 = ak[1];
                const double a2 = ak[2];
                const double a3 = ak[3];
                const double a4 = ak[4];
                const double a5 = ak[5];
                const double a6 = ak[6];
                const double a7 = ak[7];

                if (k + 6 < m) {
                    __builtin_prefetch(Bv + (k + 6) * n + jc);
                    __builtin_prefetch(Av + (k + 6) * m + ib);
                }

                for (long j = 0; j < w; j++) {
                    const double b = bk[j];
                    acc[0][j] += a0 * b;
                    acc[1][j] += a1 * b;
                    acc[2][j] += a2 * b;
                    acc[3][j] += a3 * b;
                    acc[4][j] += a4 * b;
                    acc[5][j] += a5 * b;
                    acc[6][j] += a6 * b;
                    acc[7][j] += a7 * b;
                }
            }

            /* scale and store the panel rows back */
            for (long r = 0; r < TRMM_IB; r++) {
                const double *restrict src = acc[r];
                double *restrict dst = Bv + (ib + r) * n + jc;
                if (no_scale) {
                    for (long j = 0; j < w; j++)
                        dst[j] = src[j];
                } else {
                    for (long j = 0; j < w; j++)
                        dst[j] = alpha * src[j];
                }
            }
        }

        /* ---- leftover rows (fewer than TRMM_IB) ---- */
        for (; ib < m; ib++) {
            double acc0[TRMM_CB];
            const double *restrict bi = Bv + ib * n + jc;

            for (long j = 0; j < w; j++)
                acc0[j] = bi[j];

            for (long k = ib + 1; k < m; k++) {
                const double a = Av[k * m + ib];
                const double *restrict bk = Bv + k * n + jc;
                for (long j = 0; j < w; j++)
                    acc0[j] += a * bk[j];
            }

            double *restrict bo = Bv + ib * n + jc;
            if (no_scale) {
                for (long j = 0; j < w; j++)
                    bo[j] = acc0[j];
            } else {
                for (long j = 0; j < w; j++)
                    bo[j] = alpha * acc0[j];
            }
        }
    }
}
