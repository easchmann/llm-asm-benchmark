/*
 * atax — y = A^T (A x)   (PolyBench/C "ATAX" kernel)
 *
 * A is m x n, row-major: element (i, j) is A[i*n + j].
 *
 * The floating-point results are identical to the reference loop nest:
 *   - tmp[i] accumulates the dot product of row i with x over j = 0 .. n-1
 *   - y[j] accumulates the terms tmp[i] * A[i][j] over i = 0 .. m-1
 * The only thing that changes is the schedule: rows are handled in groups of
 * 8.  This keeps 8 independent accumulation chains alive in the dot product
 * (a single chain is latency bound in strict FP semantics) and lets the
 * compiler auto-vectorise the y update, while preserving the order of every
 * single addition.
 */

void atax(long m, long n, const double *restrict A, const double *restrict x,
          double *restrict y, double *restrict tmp)
{
    long i, j;

    /* y is output only: wipe it first. */
    for (j = 0; j < n; ++j)
        y[j] = 0.0;

    /* ---- rows in groups of 8 ---- */
    for (i = 0; i + 8 <= m; i += 8) {
        const double *a0 = A +  i      * n;
        const double *a1 = A + (i + 1) * n;
        const double *a2 = A + (i + 2) * n;
        const double *a3 = A + (i + 3) * n;
        const double *a4 = A + (i + 4) * n;
        const double *a5 = A + (i + 5) * n;
        const double *a6 = A + (i + 6) * n;
        const double *a7 = A + (i + 7) * n;

        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;

        /* tmp[i] = row_i . x   (additions in j order) */
        for (j = 0; j < n; ++j) {
            const double xj = x[j];
            s0 += a0[j] * xj;
            s1 += a1[j] * xj;
            s2 += a2[j] * xj;
            s3 += a3[j] * xj;
            s4 += a4[j] * xj;
            s5 += a5[j] * xj;
            s6 += a6[j] * xj;
            s7 += a7[j] * xj;
        }

        tmp[i]     = s0;
        tmp[i + 1] = s1;
        tmp[i + 2] = s2;
        tmp[i + 3] = s3;
        tmp[i + 4] = s4;
        tmp[i + 5] = s5;
        tmp[i + 6] = s6;
        tmp[i + 7] = s7;

        /* y += tmp[i] * row_i   (rows in i order, so each y[j] sees the
           same sequence of additions as the reference implementation) */
        for (j = 0; j < n; ++j) {
            double yj = y[j];
            yj += a0[j] * s0;
            yj += a1[j] * s1;
            yj += a2[j] * s2;
            yj += a3[j] * s3;
            yj += a4[j] * s4;
            yj += a5[j] * s5;
            yj += a6[j] * s6;
            yj += a7[j] * s7;
            y[j] = yj;
        }
    }

    /* ---- leftover rows (at most 7) ---- */
    for (; i < m; ++i) {
        const double *ai = A + i * n;
        double s = 0.0;

        for (j = 0; j < n; ++j)
            s += ai[j] * x[j];

        tmp[i] = s;

        for (j = 0; j < n; ++j)
            y[j] += ai[j] * s;
    }
}
