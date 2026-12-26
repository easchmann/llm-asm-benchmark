/* atax.c
 *
 * Computes y = A^T * (A * x), where A is an m x n matrix stored row-major.
 *
 *   tmp (length m)   : scratch space for the intermediate vector A*x
 *   y  (length n)    : output, overwritten completely
 *
 * Compiles as plain C11 (gcc, x86-64 Linux).  No external calls are made.
 */

void atax(long m,
          long n,
          const double * restrict A,
          const double * restrict x,
          double * restrict y,
          double * restrict tmp)
{
    long i, j;

    /* Pass 1: tmp = A * x
     *   tmp[i] = sum_j A[i][j] * x[j]
     * A[i][j] = A[i*n + j] (row-major), so each row of A is contiguous. */
    for (i = 0; i < m; ++i) {
        const double * restrict Ai = A + i * n;
        double s = 0.0;

        for (j = 0; j < n; ++j) {
            s += Ai[j] * x[j];
        }
        tmp[i] = s;
    }

    /* Pass 2: y = A^T * tmp
     *   y[j] = sum_i A[i][j] * tmp[i]
     * y is output-only, so it is fully initialized here first. */
    for (j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    for (i = 0; i < m; ++i) {
        const double * restrict Ai = A + i * n;
        const double t = tmp[i];

        for (j = 0; j < n; ++j) {
            y[j] += Ai[j] * t;
        }
    }
}
