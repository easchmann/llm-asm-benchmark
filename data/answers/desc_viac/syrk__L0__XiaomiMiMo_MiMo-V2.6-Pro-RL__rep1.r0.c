/*
 * syrk:  C := alpha * A * A^T + beta * C
 *
 * C is n x n and A is n x m, both stored row-major.  Only the lower triangle
 * (including the diagonal) of C is read and written: C[i*n + j] for j <= i.
 * The strict upper triangle of C is left untouched.  C and A do not overlap.
 */

/*
 * Dot product of two rows of A: sum_k a[k] * b[k].
 *
 * The products are accumulated along eight independent chains: this keeps the
 * reduction latency out of the dependency chain of the inner loop and gives
 * the compiler a good chance to vectorise the loop.  The result is the sum of
 * the products, which is all the kernel needs.
 */
static inline double row_dot(const double *a, const double *b, long m)
{
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
    double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;
    double s;
    long k = 0;

    for (; k + 8 <= m; k += 8) {
        s0 += a[k + 0] * b[k + 0];
        s1 += a[k + 1] * b[k + 1];
        s2 += a[k + 2] * b[k + 2];
        s3 += a[k + 3] * b[k + 3];
        s4 += a[k + 4] * b[k + 4];
        s5 += a[k + 5] * b[k + 5];
        s6 += a[k + 6] * b[k + 6];
        s7 += a[k + 7] * b[k + 7];
    }

    s = (s0 + s1) + (s2 + s3);
    s += (s4 + s5) + (s6 + s7);

    for (; k < m; ++k)
        s += a[k] * b[k];

    return s;
}

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    long i, j;
    long bs, ii, iend;

    /* ---- C <- beta * C, lower triangle only ------------------------------- */
    if (beta != 1.0) {
        for (i = 0; i < n; ++i) {
            double *Ci = C + i * n;
            for (j = 0; j <= i; ++j)
                Ci[j] = beta * Ci[j];
        }
    }

    /*
     * ---- C <- C + alpha * A * A^T, lower triangle only --------------------
     *
     * Rows of A are handled in tiles of "bs" rows.  For one tile every row of
     * the tile is matched against all rows above the tile and against its
     * fellow rows inside the tile, so a tile only has to be loaded once; the
     * inner loop of each dot product walks two rows of A contiguously.
     *
     * The tile size is picked so that a tile of rows fits comfortably in
     * cache (about 128KB: bs * m * 8 bytes).
     */
    if (m > 0)
        bs = 16384 / m;
    else
        bs = 128;
    if (bs < 8)
        bs = 8;
    if (bs > 128)
        bs = 128;

    for (ii = 0; ii < n; ii += bs) {
        iend = ii + bs;
        if (iend > n)
            iend = n;

        /* Rows j < ii (above the tile) against the rows of the tile.
           j is the outer loop so that the tile rows stay in cache. */
        for (j = 0; j < ii; ++j) {
            const double *Aj = A + j * m;
            for (i = ii; i < iend; ++i) {
                double *Ci = C + i * n;
                double s = alpha * row_dot(A + i * m, Aj, m);
                Ci[j] += s;
            }
        }

        /* Rows and columns inside the tile, with j <= i. */
        for (i = ii; i < iend; ++i) {
            const double *Ai = A + i * m;
            double *Ci = C + i * n;
            for (j = ii; j <= i; ++j) {
                double s = alpha * row_dot(Ai, A + j * m, m);
                Ci[j] += s;
            }
        }
    }
}
