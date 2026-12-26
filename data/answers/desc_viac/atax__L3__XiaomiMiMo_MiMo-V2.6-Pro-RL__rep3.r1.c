/*
 * ATAX: y = A^T * (A * x)
 *
 * A is an m x n matrix in row-major order: element (i, j) is A[i*n + j].
 * x and y have n elements, tmp has m elements and is used as scratch space
 * for the intermediate product A * x.
 *
 * No overlapping arrays, m >= 1, n >= 1, plain C11 (gcc, x86-64 Linux).
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /*
     * Phase 1: tmp = A * x
     *
     * Each row of A is read contiguously (row-major) and the dot product is
     * accumulated in increasing j order, so the result matches a straightforward
     * reference implementation bit for bit.
     */
    for (i = 0; i < m; ++i) {
        const double *row = A + i * n;
        double s = 0.0;

        for (j = 0; j < n; ++j) {
            s += row[j] * x[j];
        }

        tmp[i] = s;
    }

    /*
     * Phase 2: y = A^T * tmp = sum_i tmp[i] * A[i, :]
     *
     * Rows of A are again streamed contiguously; tmp[i] is loaded once per row
     * and kept in a register across the whole inner loop. For each y[j] the
     * sum is taken over increasing i, matching a naive reference.
     */
    for (j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    for (i = 0; i < m; ++i) {
        const double *row = A + i * n;
        const double t = tmp[i];

        for (j = 0; j < n; ++j) {
            y[j] += row[j] * t;
        }
    }
}
