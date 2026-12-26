/*
 * atax — compute y = A^T (A x)
 *
 * Memory layout:
 *   A   : m x n matrix, row-major, element (i,j) is A[i*n + j]
 *   x   : n elements (read-only)
 *   y   : n elements (output only, initial contents undefined)
 *   tmp : m elements (scratch, written before being read by the caller if used)
 *
 * Computation:
 *   y[:] = 0
 *   for i in [0, m):
 *       tmp[i] = sum_j A[i][j] * x[j]
 *       for j in [0, n):
 *           y[j] += A[i][j] * tmp[i]
 *
 * Build: gcc -O3 -march=native -std=c11 -c atax.c
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /*
     * Local restrict aliases: the problem guarantees the arrays are disjoint,
     * so the compiler may assume these views do not alias and is free to
     * vectorize the two inner loops (they are the hot spots).
     */
    const double *restrict Ar  = A;
    const double *restrict xr  = x;
    double       *restrict yr  = y;
    double       *restrict tr  = tmp;

    long i, j;

    /* y = 0 (n elements) */
    for (j = 0; j < n; ++j) {
        yr[j] = 0.0;
    }

    for (i = 0; i < m; ++i) {
        const double *Ai = Ar + i * n;
        double s = 0.0;

        /* Row dot product: tmp[i] = A[i,:] . x */
        for (j = 0; j < n; ++j) {
            s += Ai[j] * xr[j];
        }
        tr[i] = s;

        /* Rank-1 update: y += A[i,:] .* tmp[i] */
        for (j = 0; j < n; ++j) {
            yr[j] += Ai[j] * s;
        }
    }
}
