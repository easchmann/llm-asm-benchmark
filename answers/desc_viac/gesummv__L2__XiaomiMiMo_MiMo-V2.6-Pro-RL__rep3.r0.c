/*
 * gesummv — y = alpha * (A * x) + beta * (B * x)
 *
 * A and B are n x n matrices in row-major order (element (i,j) at i*n + j).
 * tmp, x, y have n elements.  tmp is used as scratch (Ax) and its final
 * contents are not defined by this function.
 */

void gesummv(long n, double alpha, double beta,
             const double *A, const double *B, double *tmp,
             const double *x, double *y)
{
    long i, j;

    for (i = 0; i < n; ++i) {
        const double *Ai = A + i * n;   /* row i of A */
        const double *Bi = B + i * n;   /* row i of B */
        double sa = 0.0;                /* (A x)[i] */
        double sb = 0.0;                /* (B x)[i] */
        double xj;

        /* Both dot products are accumulated left-to-right, sharing the
         * load of x[j] so that x stays resident in cache for the row. */
        for (j = 0; j < n; ++j) {
            xj = x[j];
            sa += Ai[j] * xj;
            sb += Bi[j] * xj;
        }

        tmp[i] = sa;
        y[i] = alpha * sa + beta * sb;
    }
}
