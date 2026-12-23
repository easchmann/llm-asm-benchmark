/*
 * atax:  y = A^T (A x)
 *
 * Memory layout
 * -------------
 *   A   : m x n, row-major, element (i, j) is A[i*n + j]
 *   x   : length n (input)
 *   y   : length n (output only; input contents ignored)
 *   tmp : length m (scratch)
 *
 * No two arrays overlap.  The loop structure below performs every
 * reduction in exactly the order of the reference computation:
 *   - tmp[i] is accumulated over j = 0 .. n-1
 *   - y[j]   is accumulated over i = 0 .. m-1
 * so the produced values are the same as the naive implementation.
 *
 * Optimizations that do not change arithmetic:
 *   - the two inner loops over a row are kept adjacent, so the row of A is
 *     used twice back to back and stays in the L1/L2 cache; the matrix is
 *     pulled from main memory only once.
 *   - the restrict qualifiers (added on aliases of the parameters, so the
 *     required function signature is untouched) let the compiler assume the
 *     arrays do not alias:
 *       * the dot-product accumulator stays in a register instead of being
 *         spilled to memory every iteration,
 *       * the y-update loop (elementwise in j) can be auto-vectorized.
 *   - the row pointer is advanced by n instead of computing i*n, avoiding
 *     any overflow of long index arithmetic for very large shapes.
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    const double *__restrict a  = A;
    const double *__restrict xv = x;
    double       *__restrict yv = y;
    double       *__restrict tv = tmp;

    long i, j;
    const double *row;

    /* y = 0 */
    for (j = 0; j < n; ++j)
        yv[j] = 0.0;

    /* for each row i:  tmp[i] = row . x ;  y += row * tmp[i] */
    row = a;
    for (i = 0; i < m; ++i, row += n) {
        double t = 0.0;

        for (j = 0; j < n; ++j)
            t += row[j] * xv[j];

        tv[i] = t;

        for (j = 0; j < n; ++j)
            yv[j] += row[j] * t;
    }
}
