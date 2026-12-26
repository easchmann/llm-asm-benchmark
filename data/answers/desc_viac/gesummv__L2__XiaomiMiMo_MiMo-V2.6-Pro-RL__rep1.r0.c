/*
 * gesummv:  y = alpha * A * x + beta * B * x
 *
 * A and B are n x n matrices in row-major layout (element (i,j) at i*n + j).
 * tmp (length n) is scratch and may hold A*x; its final contents are don't-care.
 * x, y are length-n vectors; the initial contents of y are undefined.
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
        const double *arow = A + i * n;
        const double *brow = B + i * n;
        double ax = 0.0;
        double bx = 0.0;

        /*
         * Single pass over the two rows: x is read n times in total (it stays
         * hot in cache), and both row vectors are streamed once.
         * Accumulation order over j is 0..n-1, matching a plain reference loop.
         */
        for (j = 0; j < n; ++j) {
            double xj = x[j];
            ax += arow[j] * xj;
            bx += brow[j] * xj;
        }

        tmp[i] = ax;                  /* A*x kept in the scratch vector */
        y[i]   = alpha * ax + beta * bx;
    }
}
