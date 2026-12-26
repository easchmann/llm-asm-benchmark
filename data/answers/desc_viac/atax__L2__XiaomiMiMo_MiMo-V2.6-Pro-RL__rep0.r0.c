/* atax.c
 *
 * Computes y = A^T (A x) for an m x n matrix A stored row-major
 * (element (i, j) at A[i*n + j]), a vector x of length n and a vector
 * y of length n.  tmp (length m) is used to hold the intermediate
 * product A x.
 *
 *   tmp := A * x   (tmp[i] = sum_j A[i][j] * x[j])
 *   y   := A^T tmp (y[j]   = sum_i A[i][j] * tmp[i])
 *
 * Plain C11, no libraries needed.
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* Pass 1: tmp = A * x.  Each row of A is walked contiguously, so the
     * matrix is streamed through memory exactly once. */
    for (i = 0; i < m; ++i) {
        const double *Ai = A + i * n;
        double s = 0.0;

        for (j = 0; j < n; ++j) {
            s += Ai[j] * x[j];
        }

        tmp[i] = s;
    }

    /* Pass 2: y = A^T * tmp.  For every row i a scalar t = tmp[i] is
     * broadcast over the whole row; the updates of the distinct y[j]
     * are independent of each other. */
    {
        const double *A0 = A;      /* first row: initializes y, */
        const double t0 = tmp[0];  /* eliminating a separate zeroing pass.
                                    * (0.0 + z == z exactly, so the result is
                                    * numerically identical to summing from 0.) */

        for (j = 0; j < n; ++j) {
            y[j] = t0 * A0[j];
        }
    }

    for (i = 1; i < m; ++i) {
        const double *Ai = A + i * n;
        const double t = tmp[i];

        for (j = 0; j < n; ++j) {
            y[j] += t * Ai[j];
        }
    }
}
