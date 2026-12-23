/*
 * gesummv
 *
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = sum_j B[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * y[i]
 *
 * A and B are n x n matrices in row-major order (element (i,j) at i*n + j).
 * tmp is scratch space (its final contents are unspecified), y is output.
 * None of the arrays overlap.
 *
 * The work is done in column blocks so that a slice of x stays cache
 * resident while the rows of A and B are streamed through memory.  The
 * inner index always increases across blocks, so the left-to-right
 * accumulation order of a straightforward implementation is preserved
 * exactly; only the cache behaviour differs.
 */

void gesummv(long n, double alpha, double beta,
             const double *restrict A,
             const double *restrict B,
             double *restrict tmp,
             const double *restrict x,
             double *restrict y)
{
    const long block = 256;
    long i, j, jb, jend;

    if (n <= 0)
        return;

    /* Zero the accumulators (O(n), negligible against the O(n^2) work). */
    for (i = 0; i < n; ++i) {
        tmp[i] = 0.0;
        y[i]   = 0.0;
    }

    for (jb = 0; jb < n; jb += block) {
        const double *xb = x + jb;
        long len = n - jb;
        if (len > block)
            len = block;
        jend = len;

        for (i = 0; i < n; ++i) {
            const double *ai = A + i * n + jb;
            const double *bi = B + i * n + jb;
            double s = tmp[i];
            double t = y[i];

            for (j = 0; j < jend; ++j) {
                const double xj = xb[j];
                s += ai[j] * xj;
                t += bi[j] * xj;
            }

            tmp[i] = s;
            y[i]   = t;
        }
    }

    /* y[i] <- alpha * tmp[i] + beta * y[i] */
    for (i = 0; i < n; ++i) {
        const double at = alpha * tmp[i];
        const double by = beta * y[i];
        y[i] = at + by;
    }
}
