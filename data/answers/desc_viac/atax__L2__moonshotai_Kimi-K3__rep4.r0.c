/*
 * atax: compute y = A^T (A x)
 *
 *   A: m x n row-major matrix  (A[i*n + j] is element (i, j))
 *   x: vector of length n
 *   y: vector of length n (output, initial contents undefined)
 *   tmp: scratch vector of length m (holds A x)
 *
 * C11, no SIMD intrinsics, no inline assembly.
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* The caller guarantees that no two arrays overlap, so restrict
       is safe and enables the compiler to vectorize the inner loops. */
    const double *restrict a = A;
    const double *restrict xv = x;
    double *restrict yv = y;
    double *restrict tv = tmp;

    /* tmp = A x  (length m) */
    for (long i = 0; i < m; ++i) {
        const double *row = a + i * n;
        double s = 0.0;
        for (long j = 0; j < n; ++j)
            s += row[j] * xv[j];
        tv[i] = s;
    }

    /* y = A^T tmp  (length n) */
    for (long j = 0; j < n; ++j)
        yv[j] = 0.0;

    for (long i = 0; i < m; ++i) {
        const double *row = a + i * n;
        const double t = tv[i];
        for (long j = 0; j < n; ++j)
            yv[j] += row[j] * t;
    }
}
