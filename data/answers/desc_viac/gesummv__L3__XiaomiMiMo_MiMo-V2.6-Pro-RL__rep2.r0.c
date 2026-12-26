/*
 * gesummv — generalized sum of matrix-vector products
 *
 *   tmp = A * x
 *   y   = alpha * (A * x) + beta * (B * x)
 *
 * A and B are n x n, stored row-major (element (i,j) at index i*n + j).
 * tmp, x, y have n elements. tmp is used as scratch space.
 */

void gesummv(long n,
             double alpha,
             double beta,
             const double *A,
             const double *B,
             double *tmp,
             const double *x,
             double *y)
{
    long i, j;

    for (i = 0; i < n; ++i) {
        const double *rowA = A + i * n;
        const double *rowB = B + i * n;
        double accA = 0.0;
        double accB = 0.0;

        for (j = 0; j < n; ++j) {
            const double xj = x[j];
            accA += rowA[j] * xj;
            accB += rowB[j] * xj;
        }

        tmp[i] = accA;
        y[i]   = alpha * accA + beta * accB;
    }
}
