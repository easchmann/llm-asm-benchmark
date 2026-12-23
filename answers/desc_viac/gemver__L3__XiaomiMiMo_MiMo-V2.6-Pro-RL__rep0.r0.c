/*
 * gemver(n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z)
 *
 *     A  <- A + u1 * v1^T + u2 * v2^T
 *     x  <- x + beta * A^T * y + z
 *     w  <- w + alpha * A * x
 *
 * A is an n x n matrix in row-major order; A, x and w are updated in
 * place starting from their incoming values.  The three steps are
 * evaluated exactly in the order given above (step 3 uses the value of
 * x produced by step 2).
 *
 * The loops are cache blocked: long row segments of A are streamed
 * through the cache in tiles, so the tails of v1/v2 and the vector x
 * are not re-fetched from memory once per row.  The arithmetic itself
 * is the straightforward one, accumulated in the natural order.
 */

#define GEMVER_JB 256   /* column tile width  */
#define GEMVER_IB 64    /* row tile height    */

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    double psum[GEMVER_JB];   /* step 2: one partial sum per column */
    double rsum[GEMVER_IB];   /* step 3: one partial sum per row    */

    long i, j, k, r;
    long ib, jb, iend, jend, len;

    /* ------------------------------------------------------------------
     * Step 1:  A += u1 * v1^T + u2 * v2^T
     * ------------------------------------------------------------------ */
    for (jb = 0; jb < n; jb += GEMVER_JB) {
        jend = jb + GEMVER_JB;
        if (jend > n) jend = n;

        for (i = 0; i < n; ++i) {
            const double u1i = u1[i];
            const double u2i = u2[i];
            double *Ai = A + i * n;

            for (j = jb; j < jend; ++j)
                Ai[j] += u1i * v1[j] + u2i * v2[j];
        }
    }

    /* ------------------------------------------------------------------
     * Step 2:  x += beta * A^T * y + z
     * ------------------------------------------------------------------ */
    for (jb = 0; jb < n; jb += GEMVER_JB) {
        jend = jb + GEMVER_JB;
        if (jend > n) jend = n;
        len = jend - jb;

        for (k = 0; k < len; ++k)
            psum[k] = 0.0;

        for (i = 0; i < n; ++i) {
            const double yi = y[i];
            const double *Ai = A + i * n + jb;

            for (k = 0; k < len; ++k)
                psum[k] += Ai[k] * yi;
        }

        for (k = 0; k < len; ++k) {
            j = jb + k;
            x[j] += beta * psum[k] + z[j];
        }
    }

    /* ------------------------------------------------------------------
     * Step 3:  w += alpha * A * x    (x is already the updated one)
     * ------------------------------------------------------------------ */
    for (ib = 0; ib < n; ib += GEMVER_IB) {
        iend = ib + GEMVER_IB;
        if (iend > n) iend = n;
        len = iend - ib;

        for (r = 0; r < len; ++r)
            rsum[r] = 0.0;

        for (jb = 0; jb < n; jb += GEMVER_JB) {
            jend = jb + GEMVER_JB;
            if (jend > n) jend = n;

            for (i = ib, r = 0; i < iend; ++i, ++r) {
                const double *Ai = A + i * n + jb;
                double s = 0.0;

                for (j = jb; j < jend; ++j)
                    s += Ai[j] * x[j];

                rsum[r] += s;
            }
        }

        for (r = 0; r < len; ++r)
            w[ib + r] += alpha * rsum[r];
    }
}
