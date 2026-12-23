/*
 * atax :  y = A^T (A * x)
 *
 * A   : m x n matrix, row major   (A(i,j) = A[i*n + j])
 * x   : n elements
 * y   : n elements, output only (its initial contents are ignored)
 * tmp : m elements, scratch      (tmp[i] = (A*x)[i] on exit)
 *
 * The reference loop nest is
 *
 *   for (j = 0; j < n; j++) y[j] = 0.0;
 *   for (i = 0; i < m; i++) {
 *       tmp[i] = 0.0;
 *       for (j = 0; j < n; j++) tmp[i] += A[i*n + j] * x[j];
 *       for (j = 0; j < n; j++) y[j]   += A[i*n + j] * tmp[i];
 *   }
 *
 * Numerical behaviour
 * -------------------
 * Every floating point addition is performed in exactly the same sequence as
 * in the reference: each dot product accumulates over j = 0..n-1 in that
 * order, and each y[j] accumulates its contributions in the order
 * i = 0..m-1.  The code only interleaves *independent* accumulation chains
 * (different rows) and switches between equivalent memory access patterns;
 * it never re-associates a single sum.  Results are therefore bit identical
 * to the reference for any compiler flags that do not themselves re-associate
 * FP expressions.
 *
 * Optimisations
 * -------------
 *  - the two passes over a row of A are kept back to back, so every element
 *    of A leaves DRAM only once and the second read comes out of L1;
 *  - 4 rows (2/1 for leftovers) are worked on at a time: four short
 *    accumulation chains are in flight instead of one long stalled chain
 *    (the FMA dependency latency no longer limits throughput);
 *  - the y-updates of a whole row group are fused into a single pass:
 *    y is loaded/stored once per element instead of once per row;
 *  - local "restrict" aliases give the compiler the no-alias information the
 *    input contract promises, so the element-wise loops vectorise cleanly
 *    without runtime alias versioning;
 *  - if n is so large that a vector of x/y no longer fits in cache
 *    (heuristic: n > 2^20 columns), the columns are processed in tiles, so
 *    that each tile of x and of y is kept in L1 while all rows are streamed
 *    over it.  Tiles are visited in increasing column order, hence the
 *    accumulation order is still exactly j = 0..n-1.
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* local restrict aliases; all accesses to the arrays go through these */
    double       * restrict yp = y;
    const double * restrict ap = A;
    const double * restrict xp = x;
    double       * restrict tp = tmp;

    long i, j;

    for (j = 0; j < n; ++j)
        yp[j] = 0.0;

    if (n <= (1L << 20)) {

        /* ---- default path: rows of A stay in L1 between the two passes ---- */

        for (i = 0; i + 4 <= m; i += 4) {
            const double *r0 = ap + i * n;
            const double *r1 = r0 + n;
            const double *r2 = r1 + n;
            const double *r3 = r2 + n;
            double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;

            for (j = 0; j < n; ++j) {
                const double xj = xp[j];
                s0 += r0[j] * xj;
                s1 += r1[j] * xj;
                s2 += r2[j] * xj;
                s3 += r3[j] * xj;
            }

            tp[i + 0] = s0;
            tp[i + 1] = s1;
            tp[i + 2] = s2;
            tp[i + 3] = s3;

            for (j = 0; j < n; ++j) {
                double t = yp[j];
                t += r0[j] * s0;
                t += r1[j] * s1;
                t += r2[j] * s2;
                t += r3[j] * s3;
                yp[j] = t;
            }
        }

        for (; i + 2 <= m; i += 2) {
            const double *r0 = ap + i * n;
            const double *r1 = r0 + n;
            double s0 = 0.0, s1 = 0.0;

            for (j = 0; j < n; ++j) {
                const double xj = xp[j];
                s0 += r0[j] * xj;
                s1 += r1[j] * xj;
            }

            tp[i + 0] = s0;
            tp[i + 1] = s1;

            for (j = 0; j < n; ++j) {
                double t = yp[j];
                t += r0[j] * s0;
                t += r1[j] * s1;
                yp[j] = t;
            }
        }

        for (; i < m; ++i) {
            const double *r0 = ap + i * n;
            double s = 0.0;

            for (j = 0; j < n; ++j)
                s += r0[j] * xp[j];

            tp[i] = s;

            for (j = 0; j < n; ++j)
                yp[j] += r0[j] * s;
        }

    } else {

        /* ---- huge n: work column tile by column tile (x and y stay in L1) ---- */

        const long nb = 1024;                 /* 8 KiB per tile of x and of y */

        for (i = 0; i < m; ++i)
            tp[i] = 0.0;

        /* pass 1:  tmp = A * x   (partial sums, tiles in increasing column order) */
        for (long jb = 0; jb < n; jb += nb) {
            const long jlen = (n - jb < nb) ? (n - jb) : nb;

            for (i = 0; i + 4 <= m; i += 4) {
                const double *p0 = ap + i * n + jb;
                const double *p1 = p0 + n;
                const double *p2 = p1 + n;
                const double *p3 = p2 + n;
                double s0 = tp[i + 0], s1 = tp[i + 1], s2 = tp[i + 2], s3 = tp[i + 3];

                for (j = 0; j < jlen; ++j) {
                    const double xj = xp[jb + j];
                    s0 += p0[j] * xj;
                    s1 += p1[j] * xj;
                    s2 += p2[j] * xj;
                    s3 += p3[j] * xj;
                }

                tp[i + 0] = s0;
                tp[i + 1] = s1;
                tp[i + 2] = s2;
                tp[i + 3] = s3;
            }

            for (; i < m; ++i) {
                const double *p0 = ap + i * n + jb;
                double s = tp[i];

                for (j = 0; j < jlen; ++j)
                    s += p0[j] * xp[jb + j];

                tp[i] = s;
            }
        }

        /* pass 2:  y += A^T * tmp  (rows in increasing order per column) */
        for (long jb = 0; jb < n; jb += nb) {
            const long jlen = (n - jb < nb) ? (n - jb) : nb;

            for (i = 0; i + 4 <= m; i += 4) {
                const double *p0 = ap + i * n + jb;
                const double *p1 = p0 + n;
                const double *p2 = p1 + n;
                const double *p3 = p2 + n;
                const double s0 = tp[i + 0], s1 = tp[i + 1], s2 = tp[i + 2], s3 = tp[i + 3];

                for (j = 0; j < jlen; ++j) {
                    double t = yp[jb + j];
                    t += p0[j] * s0;
                    t += p1[j] * s1;
                    t += p2[j] * s2;
                    t += p3[j] * s3;
                    yp[jb + j] = t;
                }
            }

            for (; i < m; ++i) {
                const double *p0 = ap + i * n + jb;
                const double s = tp[i];

                for (j = 0; j < jlen; ++j)
                    yp[jb + j] += p0[j] * s;
            }
        }
    }
}
