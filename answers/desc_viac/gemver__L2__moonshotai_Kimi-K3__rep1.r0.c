/*
 * gemver:  A = A + u1 v1^T + u2 v2^T
 *          x = x + beta * A^T y + z
 *          w = w + alpha * A x
 *
 * A is n x n, row-major: element (i,j) is A[i*n + j].
 * All vectors have n elements.  No two arrays overlap.
 *
 * Plain C11; no external headers needed.
 */

void gemver(long n, double alpha, double beta,
            double *A, const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x, const double *y, const double *z)
{
    /* The caller guarantees that no two arrays overlap, so hand the
       compiler restrict-qualified aliases to enable vectorization. */
    double       *restrict a  = A;
    double       *restrict xr = x;
    double       *restrict wr = w;
    const double *restrict u1r = u1;
    const double *restrict v1r = v1;
    const double *restrict u2r = u2;
    const double *restrict v2r = v2;
    const double *restrict yr  = y;
    const double *restrict zr  = z;

    long i, j;

    /* Step 1: A = A + u1 v1^T + u2 v2^T (row by row) */
    for (i = 0; i < n; i++) {
        double *row = a + i * n;
        const double s1 = u1r[i];
        const double s2 = u2r[i];
        for (j = 0; j < n; j++)
            row[j] += s1 * v1r[j] + s2 * v2r[j];
    }

    /* Step 2: x = x + beta * A^T y + z
       Accumulate column-wise result row by row for unit-stride access. */
    for (j = 0; j < n; j++)
        xr[j] += zr[j];

    for (i = 0; i < n; i++) {
        const double *row = a + i * n;
        const double t = beta * yr[i];
        for (j = 0; j < n; j++)
            xr[j] += t * row[j];
    }

    /* Step 3: w = w + alpha * A x (one dot product per row) */
    for (i = 0; i < n; i++) {
        const double *row = a + i * n;
        double s = 0.0;
        for (j = 0; j < n; j++)
            s += row[j] * xr[j];
        wr[i] += alpha * s;
    }
}
