/*
 * gemver
 *
 *   A = A + u1 * v1^T + u2 * v2^T        (A is n x n, row-major)
 *   x = x + beta * A^T * y + z
 *   w = w + alpha * A * x
 *
 * A, x and w are updated in place from their incoming values, all other
 * arrays are read-only, and no two arrays overlap.
 *
 * Every phase walks its arrays with unit stride and without loop-carried
 * dependencies (other than the ones that are order preserving), so gcc can
 * vectorise all of them.  In phases 1-3 the arithmetic of the reference is
 * reproduced exactly; only the dot product of phase 4 groups its terms
 * (mathematically the same value) so that it is not limited by the
 * latency of a single adder chain.
 */

void gemver(long n, double alpha, double beta, double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x,
            const double *y, const double *z)
{
    /* Disjoint arrays -> restrict lets the compiler keep its vectors in
       registers and assume that the read-only arrays do not interfere with
       the modified ones. */
    double *__restrict Am = A;
    double *__restrict wm = w;
    double *__restrict xp = x;
    const double *__restrict u1p = u1;
    const double *__restrict v1p = v1;
    const double *__restrict u2p = u2;
    const double *__restrict v2p = v2;
    const double *__restrict yp = y;
    const double *__restrict zp = z;

    long i, j;

    /* ---- 1.  A = A + u1 * v1^T + u2 * v2^T ----
     * One row of A at a time: the row, v1 and v2 are three unit-stride
     * streams.  The evaluation order of the reference
     * ((A + u1*v1) + u2*v2) is kept literally. */
    for (i = 0; i < n; ++i) {
        double *__restrict row = Am + i * n;
        const double a1 = u1p[i];
        const double a2 = u2p[i];
        for (j = 0; j < n; ++j)
            row[j] = row[j] + a1 * v1p[j] + a2 * v2p[j];
    }

    /* ---- 2.  x = x + beta * A^T * y ----
     * The reference walks a column of A (stride n); instead we walk one
     * whole row of A per j and update every element of x.  Both A and x
     * are then unit-stride.  For a fixed i the contributions are still
     * accumulated in increasing j order, with the exact expression
     * ((beta * A) * y). */
    for (j = 0; j < n; ++j) {
        const double *__restrict row = Am + j * n;
        const double yj = yp[j];
        for (i = 0; i < n; ++i)
            xp[i] = xp[i] + beta * row[i] * yj;
    }

    /* ---- 3.  x = x + z ---- */
    for (i = 0; i < n; ++i)
        xp[i] = xp[i] + zp[i];

    /* ---- 4.  w = w + alpha * A * x ----
     * Row of A and the whole of x are unit-stride.  Eight independent
     * accumulators remove the latency chain of the summation; the alpha
     * factor is applied once per row so that the loop is two flops per
     * element.  w[i] = w[i] + alpha * sum_j A[i][j]*x[j] is exactly the
     * mathematical value of the reference. */
    for (i = 0; i < n; ++i) {
        const double *__restrict row = Am + i * n;
        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;

        for (j = 0; j <= n - 8; j += 8) {
            s0 += row[j + 0] * xp[j + 0];
            s1 += row[j + 1] * xp[j + 1];
            s2 += row[j + 2] * xp[j + 2];
            s3 += row[j + 3] * xp[j + 3];
            s4 += row[j + 4] * xp[j + 4];
            s5 += row[j + 5] * xp[j + 5];
            s6 += row[j + 6] * xp[j + 6];
            s7 += row[j + 7] * xp[j + 7];
        }
        for (; j < n; ++j)
            s0 += row[j] * xp[j];

        wm[i] = wm[i] + alpha * ((s0 + s1) + (s2 + s3) + (s4 + s5) + (s6 + s7));
    }
}
