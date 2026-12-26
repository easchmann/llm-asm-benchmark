/*
 * syrk:  C <- beta * C + alpha * A * A^T   (lower triangle of C only)
 *
 * C is n x n and A is n x m, both row-major: element (i, j) of a matrix with
 * c columns is stored at index i*c + j.  Only the entries of C with j <= i
 * are read and written; the entries above the diagonal are left untouched.
 *
 * The update is carried out in cache blocks of (rows of C) x (columns of C) x
 * (columns of A).  Inside a block a 4 x 4 micro kernel accumulates the
 * partial dot products in registers and then adds alpha * d[p][q] to
 * C[i0+p][j0+q].  k is traversed in increasing order for every entry, so the
 * inner product of two rows is summed in the same order as a plain
 *
 *      for (k = 0; k < m; ++k) s += A[i][k] * A[j][k];
 *
 * Edge tiles (fewer than 4 rows or columns) are handled by a small generic
 * kernel.  Tail values of the k loop are handled inside the kernels as well.
 */

#define SYRK_MR 4    /* rows of C kept in the micro kernel    */
#define SYRK_NR 4    /* columns of C kept in the micro kernel */
#define SYRK_MC 64   /* rows of C per cache block             */
#define SYRK_NC 64   /* columns of C per cache block          */
#define SYRK_KC 256  /* segment length along the k loop       */

static long syrk_min(long a, long b)
{
    return (a < b) ? a : b;
}

/*
 * Generic edge kernel:  C[i][j] += alpha * sum_k A[i][k] * A[j][k]
 * for the rows i in [i0, i1), the columns j in [j0, j1) with j <= i, and the
 * columns k of A in [k0, k1).  A has m columns and C has n columns.
 */
static void syrk_tail(long i0, long i1, long j0, long j1,
                      long k0, long k1,
                      long m, long n,
                      double alpha,
                      double * restrict C, const double * restrict A)
{
    long i, j, k;

    for (i = i0; i < i1; ++i) {
        const double *ar = A + i * m;
        double *cr = C + i * n;
        long jm = j1 - 1;
        if (jm > i) {
            jm = i;
        }
        for (j = j0; j <= jm; ++j) {
            const double *br = A + j * m;
            double s = 0.0;

            for (k = k0; k < k1; ++k) {
                s += ar[k] * br[k];
            }
            cr[j] += alpha * s;
        }
    }
}

/*
 * Micro kernel:  4 x 4 sub block of the lower triangle of C.
 *
 *      C[i0+p][j0+q] += alpha * sum_{k in [k0,k1)} A[i0+p][k] * A[j0+q][k]
 *
 * for p, q in [0, 4), and only when j0+q <= i0+p.  The sixteen accumulators
 * are kept in registers, which gives reuse of the loaded A values; every
 * accumulator receives exactly one addition per k in increasing k order, so
 * the order of summation is the natural one.
 */
static void syrk_block(long i0, long j0,
                       long k0, long k1,
                       long m, long n,
                       double alpha,
                       double * restrict C, const double * restrict A)
{
    const long K = k1 - k0;
    long kk;

    const double *a0 = A + (i0 + 0) * m + k0;
    const double *a1 = A + (i0 + 1) * m + k0;
    const double *a2 = A + (i0 + 2) * m + k0;
    const double *a3 = A + (i0 + 3) * m + k0;

    const double *b0 = A + (j0 + 0) * m + k0;
    const double *b1 = A + (j0 + 1) * m + k0;
    const double *b2 = A + (j0 + 2) * m + k0;
    const double *b3 = A + (j0 + 3) * m + k0;

    double d00 = 0.0, d01 = 0.0, d02 = 0.0, d03 = 0.0;
    double d10 = 0.0, d11 = 0.0, d12 = 0.0, d13 = 0.0;
    double d20 = 0.0, d21 = 0.0, d22 = 0.0, d23 = 0.0;
    double d30 = 0.0, d31 = 0.0, d32 = 0.0, d33 = 0.0;

    for (kk = 0; kk < K; ++kk) {
        const double x0 = a0[kk], x1 = a1[kk], x2 = a2[kk], x3 = a3[kk];
        const double y0 = b0[kk], y1 = b1[kk], y2 = b2[kk], y3 = b3[kk];

        d00 += x0 * y0;
        d01 += x0 * y1;
        d02 += x0 * y2;
        d03 += x0 * y3;

        d10 += x1 * y0;
        d11 += x1 * y1;
        d12 += x1 * y2;
        d13 += x1 * y3;

        d20 += x2 * y0;
        d21 += x2 * y1;
        d22 += x2 * y2;
        d23 += x2 * y3;

        d30 += x3 * y0;
        d31 += x3 * y1;
        d32 += x3 * y2;
        d33 += x3 * y3;
    }

    {
        double *r0 = C + (i0 + 0) * n + j0;
        double *r1 = C + (i0 + 1) * n + j0;
        double *r2 = C + (i0 + 2) * n + j0;
        double *r3 = C + (i0 + 3) * n + j0;

        /* only the lower triangle (j <= i) is updated */

        if (j0 + 0 <= i0 + 0) r0[0] += alpha * d00;
        if (j0 + 1 <= i0 + 0) r0[1] += alpha * d01;
        if (j0 + 2 <= i0 + 0) r0[2] += alpha * d02;
        if (j0 + 3 <= i0 + 0) r0[3] += alpha * d03;

        if (j0 + 0 <= i0 + 1) r1[0] += alpha * d10;
        if (j0 + 1 <= i0 + 1) r1[1] += alpha * d11;
        if (j0 + 2 <= i0 + 1) r1[2] += alpha * d12;
        if (j0 + 3 <= i0 + 1) r1[3] += alpha * d13;

        if (j0 + 0 <= i0 + 2) r2[0] += alpha * d20;
        if (j0 + 1 <= i0 + 2) r2[1] += alpha * d21;
        if (j0 + 2 <= i0 + 2) r2[2] += alpha * d22;
        if (j0 + 3 <= i0 + 2) r2[3] += alpha * d23;

        if (j0 + 0 <= i0 + 3) r3[0] += alpha * d30;
        if (j0 + 1 <= i0 + 3) r3[1] += alpha * d31;
        if (j0 + 2 <= i0 + 3) r3[2] += alpha * d32;
        if (j0 + 3 <= i0 + 3) r3[3] += alpha * d33;
    }
}

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j;
    long k0, k1, i0, i1, j0, j1, ii, ii1, jj, jj1;

    if (n <= 0) {
        return;
    }

    /* C <- beta * C on the lower triangle (the only part referenced) */
    if (beta != 1.0) {
        for (i = 0; i < n; ++i) {
            double *cr = C + i * n;
            for (j = 0; j <= i; ++j) {
                cr[j] *= beta;
            }
        }
    }

    /* Nothing else to add. */
    if (alpha == 0.0 || m <= 0) {
        return;
    }

    for (k0 = 0; k0 < m; k0 += SYRK_KC) {
        k1 = syrk_min(m, k0 + SYRK_KC);

        for (i0 = 0; i0 < n; i0 += SYRK_MC) {
            i1 = syrk_min(n, i0 + SYRK_MC);

            /* every j <= i is needed with i < i1, hence j < i1 */
            for (j0 = 0; j0 < i1; j0 += SYRK_NC) {
                j1 = syrk_min(n, j0 + SYRK_NC);

                for (ii = i0; ii < i1; ii += SYRK_MR) {
                    ii1 = syrk_min(i1, ii + SYRK_MR);

                    for (jj = j0; jj < j1; jj += SYRK_NR) {
                        jj1 = syrk_min(j1, jj + SYRK_NR);

                        if (ii1 - ii == SYRK_MR && jj1 - jj == SYRK_NR) {
                            syrk_block(ii, jj, k0, k1, m, n, alpha, C, A);
                        } else {
                            syrk_tail(ii, ii1, jj, jj1, k0, k1, m, n,
                                      alpha, C, A);
                        }
                    }
                }
            }
        }
    }
}
