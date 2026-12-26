/*
 * gesummv.c
 *
 * y = alpha * A * x + beta * B * x
 *
 * A and B are n x n matrices in row-major order (element (i,j) at i*n + j).
 * tmp, x, y are vectors of length n.  A, B and x are read-only inputs,
 * y is an output-only result vector, and tmp is scratch storage whose
 * final values are irrelevant.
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
    long i;
    long j;

    for (i = 0; i < n; ++i) {
        const double *arow = A + i * n;
        const double *brow = B + i * n;
        double sa = 0.0;          /* (A * x)[i] */
        double sb = 0.0;          /* (B * x)[i] */

        for (j = 0; j < n; ++j) {
            double xj = x[j];

            sa += arow[j] * xj;
            sb += brow[j] * xj;
        }

        /* scratch: hold the unscaled (B * x) entry */
        tmp[i] = sb;

        y[i] = alpha * sa + beta * sb;
    }
}
