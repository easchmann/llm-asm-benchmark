/*
 * mvt:  x1 = x1 + A * y_1   and   x2 = x2 + A^T * y_2
 *
 * A is an n x n matrix stored in row-major order, so element (i, j)
 * is A[i*n + j].  All vectors have length n.  No two arrays overlap.
 *
 * The result is accumulated into a local scalar so that each output
 * element is read and written exactly once, matching the arithmetic
 * order x1[i] + sum_j A[i][j] * y_1[j] (and likewise for x2).
 */

void mvt(long n, double *x1, double *x2, const double *y_1,
         const double *y_2, const double *A)
{
    /* x1 = x1 + A y_1 :  x1[i] += sum_j A[i][j] * y_1[j] */
    for (long i = 0; i < n; i++) {
        const double *row = A + i * n;
        double acc = x1[i];
        for (long j = 0; j < n; j++)
            acc += row[j] * y_1[j];
        x1[i] = acc;
    }

    /* x2 = x2 + A^T y_2 :  x2[j] += sum_i A[i][j] * y_2[i] */
    for (long j = 0; j < n; j++) {
        double acc = x2[j];
        for (long i = 0; i < n; i++)
            acc += A[i * n + j] * y_2[i];
        x2[j] = acc;
    }
}
