/*
 * syrk:  C := alpha * A * A^T + beta * C
 *
 * Memory layout (row-major):
 *   C : n x n, element (i, j) at index i*n + j
 *   A : n x m, element (i, k) at index i*m + k
 *
 * Only the lower triangle of C (j <= i, diagonal included) is updated;
 * entries with j > i are left exactly as they were.
 *
 * C and A do not overlap, n >= 1, m >= 1.
 *
 * Implementation notes
 * --------------------
 * The output is processed in blocks of rows (i) and columns (j).  For every
 * output element the k-sum is accumulated with k increasing by 1 through the
 * innermost loop, so the sequence of additions is exactly the same as in a
 * plain "s = 0; for k: s += A[i][k]*A[j][k]" dot product, i.e. the results are
 * bit-identical to a naive triple loop.  The blocking only improves locality:
 * each element of a small row-panel of A is loaded once per k and reused for
 * the whole panel.
 *
 * Only indices of type long are used; no extra headers are required.
 */

#define SYRK_BLOCK 32

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    /* C and A are guaranteed not to overlap. */
    double * restrict Cp = C;
    const double * restrict Ap = A;

    /* acc[i*BS + j] holds (A * A^T)[i0+i][j0+j] while a block is computed. */
    double acc[SYRK_BLOCK * SYRK_BLOCK];
    double arow[SYRK_BLOCK];

    for (long i0 = 0; i0 < n; i0 += SYRK_BLOCK) {
        long i1 = i0 + SYRK_BLOCK;
        long ni;
        if (i1 > n) i1 = n;
        ni = i1 - i0;

        /* Column blocks j0 that can satisfy j <= i for some i in [i0, i1). */
        for (long j0 = 0; j0 < i1; j0 += SYRK_BLOCK) {
            long j1 = j0 + SYRK_BLOCK;
            long nj;
            long p;

            if (j1 > n) j1 = n;
            nj = j1 - j0;

            for (p = 0; p < ni * nj; ++p) {
                acc[p] = 0.0;
            }

            /* acc += A[block rows][:, k] * A[block cols][:, k]^T, for all k */
            for (long k = 0; k < m; ++k) {
                double * restrict accj;

                for (long i = 0; i < ni; ++i) {
                    arow[i] = Ap[(i0 + i) * m + k];
                }

                for (long j = 0; j < nj; ++j) {
                    const double av = Ap[(j0 + j) * m + k];
                    accj = acc + j * ni;
                    for (long i = 0; i < ni; ++i) {
                        accj[i] += arow[i] * av;
                    }
                }
            }

            /* Store the lower triangle of the block into C. */
            for (long i = 0; i < ni; ++i) {
                const long gi = i0 + i;
                for (long j = 0; j < nj; ++j) {
                    const long gj = j0 + j;
                    if (gj <= gi) {
                        double *c = &Cp[gi * n + gj];
                        *c = alpha * acc[j * ni + i] + beta * (*c);
                    }
                }
            }
        }
    }
}
