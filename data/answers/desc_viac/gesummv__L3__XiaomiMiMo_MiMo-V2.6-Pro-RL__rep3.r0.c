/*
 * gesummv:  y = alpha * (A * x) + beta * (B * x)
 *
 * A and B are n x n matrices in row-major order (element (i,j) at i*n + j),
 * x, tmp and y are vectors of length n.
 *
 * tmp is used as scratch space holding the intermediate row result of A * x.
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
        double sumA = 0.0;
        double sumB = 0.0;

        for (j = 0; j < n; ++j) {
            double xj = x[j];
            sumA += rowA[j] * xj;
            sumB += rowB[j] * xj;
        }

        /* intermediate result in scratch space */
        tmp[i] = sumA;

        y[i] = alpha * tmp[i] + beta * sumB;
    }
}
