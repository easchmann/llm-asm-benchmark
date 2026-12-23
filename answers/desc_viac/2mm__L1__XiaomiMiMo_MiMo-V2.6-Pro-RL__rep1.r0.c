/*
 * mm2 :  tmp = alpha * A * B ;   D = beta * D + tmp * C
 *
 *   A   : ni x nk        B  : nk x nj       C : nj x nl
 *   tmp : ni x nj        D  : ni x nl
 *
 * All matrices are stored row major: element (i,j) of a matrix with c
 * columns is at index i*c + j.  D is updated in place; tmp is scratch.
 *
 * Implementation notes:
 *   - the first stage accumulates  sum_k A[i][k]*B[k][j]  into tmp and scales
 *     the result by alpha afterwards (accumulation order over k is increasing,
 *     exactly as the mathematical definition prescribes);
 *   - cache blocking (IB x JB output tiles, KB inner tiles) keeps the reused
 *     panels in L1/L2;
 *   - every inner loop has unit stride and is manually unrolled so that the
 *     compiler can auto-vectorise it;
 *   - "restrict" is used only locally, justified by the "no overlap" guarantee.
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A,
         const double *B,
         const double *C,
         double *D)
{
    /* cache blocking parameters */
    const long IB = 64;    /* blocked rows                     */
    const long JB = 128;   /* blocked output columns           */
    const long KB = 128;   /* blocked inner dimension          */

    long ii, jj, kk;
    long i, j, k;

    /* ================= tmp = alpha * (A * B) ================= */

    if (alpha == 0.0) {
        /* tmp must be exactly zero */
        for (i = 0; i < ni; ++i) {
            double * restrict trow = tmp + i * nj;
            for (j = 0; j < nj; ++j)
                trow[j] = 0.0;
        }
    } else {
        for (ii = 0; ii < ni; ii += IB) {
            const long iend = (ni - ii < IB) ? ni : ii + IB;

            /* clear the scratch rows this block will fill */
            for (i = ii; i < iend; ++i) {
                double * restrict trow = tmp + i * nj;
                for (j = 0; j < nj; ++j)
                    trow[j] = 0.0;
            }

            for (jj = 0; jj < nj; jj += JB) {
                const long jend = (nj - jj < JB) ? nj : jj + JB;

                for (kk = 0; kk < nk; kk += KB) {
                    const long kend = (nk - kk < KB) ? nk : kk + KB;

                    for (i = ii; i < iend; ++i) {
                        double * restrict trow = tmp + i * nj;
                        const double * restrict arow = A + i * nk;

                        for (k = kk; k < kend; ++k) {
                            const double av = arow[k];
                            const double * restrict brow = B + k * nj;
                            long j1 = jj;

                            for (; j1 + 8 <= jend; j1 += 8) {
                                trow[j1 + 0] += av * brow[j1 + 0];
                                trow[j1 + 1] += av * brow[j1 + 1];
                                trow[j1 + 2] += av * brow[j1 + 2];
                                trow[j1 + 3] += av * brow[j1 + 3];
                                trow[j1 + 4] += av * brow[j1 + 4];
                                trow[j1 + 5] += av * brow[j1 + 5];
                                trow[j1 + 6] += av * brow[j1 + 6];
                                trow[j1 + 7] += av * brow[j1 + 7];
                            }
                            for (; j1 + 4 <= jend; j1 += 4) {
                                trow[j1 + 0] += av * brow[j1 + 0];
                                trow[j1 + 1] += av * brow[j1 + 1];
                                trow[j1 + 2] += av * brow[j1 + 2];
                                trow[j1 + 3] += av * brow[j1 + 3];
                            }
                            for (; j1 < jend; ++j1)
                                trow[j1] += av * brow[j1];
                        }
                    }
                }
            }

            /* scale the rows of this block by alpha */
            if (alpha != 1.0) {
                for (i = ii; i < iend; ++i) {
                    double * restrict trow = tmp + i * nj;
                    for (j = 0; j < nj; ++j)
                        trow[j] *= alpha;
                }
            }
        }
    }

    /* =============== D = beta * D + tmp * C =============== */

    for (ii = 0; ii < ni; ii += IB) {
        const long iend = (ni - ii < IB) ? ni : ii + IB;

        for (jj = 0; jj < nl; jj += JB) {
            const long jend = (nl - jj < JB) ? nl : jj + JB;

            /* apply beta (or clear) to this destination block exactly once */
            if (beta == 0.0) {
                for (i = ii; i < iend; ++i) {
                    double * restrict drow = D + i * nl;
                    for (j = jj; j < jend; ++j)
                        drow[j] = 0.0;
                }
            } else if (beta != 1.0) {
                for (i = ii; i < iend; ++i) {
                    double * restrict drow = D + i * nl;
                    for (j = jj; j < jend; ++j)
                        drow[j] *= beta;
                }
            }

            for (kk = 0; kk < nj; kk += KB) {
                const long kend = (nj - kk < KB) ? nj : kk + KB;

                for (i = ii; i < iend; ++i) {
                    double * restrict drow = D + i * nl;
                    const double * restrict trow = tmp + i * nj;

                    for (k = kk; k < kend; ++k) {
                        const double tv = trow[k];
                        const double * restrict crow = C + k * nl;
                        long j1 = jj;

                        for (; j1 + 8 <= jend; j1 += 8) {
                            drow[j1 + 0] += tv * crow[j1 + 0];
                            drow[j1 + 1] += tv * crow[j1 + 1];
                            drow[j1 + 2] += tv * crow[j1 + 2];
                            drow[j1 + 3] += tv * crow[j1 + 3];
                            drow[j1 + 4] += tv * crow[j1 + 4];
                            drow[j1 + 5] += tv * crow[j1 + 5];
                            drow[j1 + 6] += tv * crow[j1 + 6];
                            drow[j1 + 7] += tv * crow[j1 + 7];
                        }
                        for (; j1 + 4 <= jend; j1 += 4) {
                            drow[j1 + 0] += tv * crow[j1 + 0];
                            drow[j1 + 1] += tv * crow[j1 + 1];
                            drow[j1 + 2] += tv * crow[j1 + 2];
                            drow[j1 + 3] += tv * crow[j1 + 3];
                        }
                        for (; j1 < jend; ++j1)
                            drow[j1] += tv * crow[j1];
                    }
                }
            }
        }
    }
}
