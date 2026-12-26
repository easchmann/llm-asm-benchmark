/* gemver -- C11 implementation (row-major storage, no temporary arrays) */

void gemver(long n, double alpha, double beta, double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x,
            const double *y, const double *z)
{
    long i, j, jj;

    /* -------------------------------------------------------------
     * 1) A = A + u1 * v1^T + u2 * v2^T
     *    A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * Rows are traversed contiguously in memory.
     * ------------------------------------------------------------- */
    for (i = 0; i < n; ++i) {
        double *Ai = A + i * n;
        const double u1i = u1[i];
        const double u2i = u2[i];

        for (j = 0; j < n; ++j) {
            Ai[j] += u1i * v1[j] + u2i * v2[j];
        }
    }

    /* -------------------------------------------------------------
     * 2) x = x + beta * A^T * y + z
     *    x[j] = (x[j] + beta * sum_i A[i][j]*y[i]) + z[j]
     *
     * The sum over i is accumulated for several neighbouring columns
     * at a time so that A is read sequentially (the order in which the
     * partial sums are formed per column is i = 0..n-1, i.e. the plain
     * mathematical expression above).
     * ------------------------------------------------------------- */
    jj = 0;
    for (; jj + 8 <= n; jj += 8) {
        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;

        for (i = 0; i < n; ++i) {
            const double yi = y[i];
            const double *Ai = A + i * n + jj;

            s0 += Ai[0] * yi;
            s1 += Ai[1] * yi;
            s2 += Ai[2] * yi;
            s3 += Ai[3] * yi;
            s4 += Ai[4] * yi;
            s5 += Ai[5] * yi;
            s6 += Ai[6] * yi;
            s7 += Ai[7] * yi;
        }

        x[jj + 0] = (x[jj + 0] + beta * s0) + z[jj + 0];
        x[jj + 1] = (x[jj + 1] + beta * s1) + z[jj + 1];
        x[jj + 2] = (x[jj + 2] + beta * s2) + z[jj + 2];
        x[jj + 3] = (x[jj + 3] + beta * s3) + z[jj + 3];
        x[jj + 4] = (x[jj + 4] + beta * s4) + z[jj + 4];
        x[jj + 5] = (x[jj + 5] + beta * s5) + z[jj + 5];
        x[jj + 6] = (x[jj + 6] + beta * s6) + z[jj + 6];
        x[jj + 7] = (x[jj + 7] + beta * s7) + z[jj + 7];
    }

    /* remaining columns (also handles n < 8) */
    for (; jj < n; ++jj) {
        double s = 0.0;

        for (i = 0; i < n; ++i) {
            s += A[i * n + jj] * y[i];
        }
        x[jj] = (x[jj] + beta * s) + z[jj];
    }

    /* -------------------------------------------------------------
     * 3) w = w + alpha * A * x
     *    w[i] += alpha * sum_j A[i][j]*x[j]
     * A and x are both scanned sequentially.
     * ------------------------------------------------------------- */
    for (i = 0; i < n; ++i) {
        const double *Ai = A + i * n;
        double s = 0.0;

        for (j = 0; j < n; ++j) {
            s += Ai[j] * x[j];
        }
        w[i] += alpha * s;
    }
}
