/*
 * trmv -- y = L * x with L lower triangular, stored row-major.
 *
 * L is n x n and element (i, j) of L is at L[i * n + j].  Only the entries
 * with j <= i belong to the matrix, everything above the diagonal is
 * garbage and stays unused.  x and y hold n elements and none of the three
 * arrays overlap.  The result is
 *
 *      y[i] = sum_{j = 0..i} L[i*n + j] * x[j]        (0 <= i < n)
 *
 * Row i is accumulated in the order j = 0, 1, ..., i, exactly like the
 * reference triple loop, so every row is done with the same sequence of
 * operations.
 *
 * Performance: for a single row the loop leaves the processor with one
 * chain of dependent additions (about four cycles per element on current
 * x86-64 hardware).  Rows are independent of each other, so eight rows are
 * accumulated simultaneously: eight independent chains, one per row, while
 * each row keeps its own accumulator chain in the original order.  A block
 * of eight rows beginning at i0 shares the common part j = 0..i0; the short
 * remainder (row i0+k needs j = i0+1 .. i0+k) is added afterwards, row by
 * row, still in increasing j order.
 *
 * When the compiler is allowed to re-associate floating point additions
 * (-ffast-math / -Ofast, which defines __FAST_MATH__) a single plain dot
 * product per row is the better target, because the vectoriser turns it
 * into a SIMD reduction; that variant is used in that case.
 */

#if !defined(__FAST_MATH__)

/* Add the terms j = jlo .. jhi of one row to the total a (jlo > jhi: nothing). */
static double trmv_add_terms(double a, const double *restrict row,
                             const double *restrict xp, long jlo, long jhi)
{
    for (long j = jlo; j <= jhi; ++j)
        a += row[j] * xp[j];
    return a;
}

#endif

void trmv(long n, const double *L, const double *x, double *y)
{
    const double *restrict Lp = L;
    const double *restrict xp = x;
    double *restrict yp = y;

    if (n < 1)
        return;

#if defined(__FAST_MATH__)

    /* Re-association allowed: give the compiler an ordinary reduction. */
    for (long i = 0; i < n; ++i) {
        const double *row = Lp + i * n;
        double a = 0.0;
        for (long j = 0; j <= i; ++j)
            a += row[j] * xp[j];
        yp[i] = a;
    }

#else

    long i = 0;

    /* ---------------- eight rows at a time ---------------- */
    for (; i + 8 <= n; i += 8) {
        const double *r0 = Lp + i * n;
        const double *r1 = r0 + n;
        const double *r2 = r1 + n;
        const double *r3 = r2 + n;
        const double *r4 = r3 + n;
        const double *r5 = r4 + n;
        const double *r6 = r5 + n;
        const double *r7 = r6 + n;

        double a0 = 0.0, a1 = 0.0, a2 = 0.0, a3 = 0.0;
        double a4 = 0.0, a5 = 0.0, a6 = 0.0, a7 = 0.0;

        /* j = 0 .. i is common to all eight rows of the block. */
        for (long j = 0; j <= i; ++j) {
            const double xj = xp[j];
            a0 += r0[j] * xj;
            a1 += r1[j] * xj;
            a2 += r2[j] * xj;
            a3 += r3[j] * xj;
            a4 += r4[j] * xj;
            a5 += r5[j] * xj;
            a6 += r6[j] * xj;
            a7 += r7[j] * xj;
        }

        /*
         * Row i+k still needs j = i+1 .. i+k.  These terms are added after
         * the common part, still in increasing j order, so the sum of each
         * row is formed exactly as in the reference loop.
         */
        a1 = trmv_add_terms(a1, r1, xp, i + 1, i + 1);
        a2 = trmv_add_terms(a2, r2, xp, i + 1, i + 2);
        a3 = trmv_add_terms(a3, r3, xp, i + 1, i + 3);
        a4 = trmv_add_terms(a4, r4, xp, i + 1, i + 4);
        a5 = trmv_add_terms(a5, r5, xp, i + 1, i + 5);
        a6 = trmv_add_terms(a6, r6, xp, i + 1, i + 6);
        a7 = trmv_add_terms(a7, r7, xp, i + 1, i + 7);

        yp[i]     = a0;
        yp[i + 1] = a1;
        yp[i + 2] = a2;
        yp[i + 3] = a3;
        yp[i + 4] = a4;
        yp[i + 5] = a5;
        yp[i + 6] = a6;
        yp[i + 7] = a7;
    }

    /* ---------------- remaining rows (fewer than eight) ---------------- */
    for (; i < n; ++i) {
        const double *row = Lp + i * n;
        double a = 0.0;
        for (long j = 0; j <= i; ++j)
            a += row[j] * xp[j];
        yp[i] = a;
    }

#endif
}
