/*
 * gesummv: y = alpha * A * x + beta * B * x
 *
 * A, B : n x n matrices, row-major (element (i,j) at index i*n + j)
 * x, y, tmp : vectors of length n
 *   - y is output only
 *   - tmp is scratch (here it holds A*x)
 * - Plain C11, no assembly, no intrinsics.
 */

void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    long i, j;

    for (i = 0; i < n; ++i) {
        const double *rowA = A + i * n;
        const double *rowB = B + i * n;
        double sA = 0.0;
        double sB = 0.0;

        for (j = 0; j < n; ++j) {
            const double xj = x[j];
            sA += rowA[j] * xj;
            sB += rowB[j] * xj;
        }

        tmp[i] = sA;                       /* intermediate A*x        */
        y[i]   = alpha * sA + beta * sB;   /* alpha*A*x + beta*B*x    */
    }
}
