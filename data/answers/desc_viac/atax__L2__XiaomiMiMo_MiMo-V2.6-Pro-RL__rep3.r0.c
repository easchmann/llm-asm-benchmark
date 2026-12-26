/*
 * atax:
 *
 *     tmp = A * x          (length m)
 *     y   = A^T * tmp      (length n)
 *
 * Memory layout
 * -------------
 *   A   : m x n matrix stored row-major; element (i, j) is A[i * n + j]
 *   x   : length n
 *   y   : length n, output only (no need to initialize it)
 *   tmp : length m, scratch space used to hold A * x
 *
 * The loops are ordered so that every inner loop walks contiguous memory
 * (both matrix rows and vectors are accessed with unit stride), which lets
 * the compiler turn them into efficient streaming code.
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* ---- tmp = A * x :  tmp[i] = sum_j A[i][j] * x[j] ---- */
    for (i = 0; i < m; ++i) {
        const double *Ai = A + i * n;
        double s = 0.0;

        for (j = 0; j < n; ++j) {
            s += Ai[j] * x[j];
        }
        tmp[i] = s;
    }

    /* ---- y = A^T * tmp :  y[j] = sum_i tmp[i] * A[i][j] ---- */

    /* Initialize the output with zeros, then accumulate one matrix row at a
       time: for each row i, y += tmp[i] * A[i][:], which is a unit-stride
       axpy over that row. */
    for (j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    for (i = 0; i < m; ++i) {
        const double *Ai = A + i * n;
        const double ti = tmp[i];

        for (j = 0; j < n; ++j) {
            y[j] += ti * Ai[j];
        }
    }
}
