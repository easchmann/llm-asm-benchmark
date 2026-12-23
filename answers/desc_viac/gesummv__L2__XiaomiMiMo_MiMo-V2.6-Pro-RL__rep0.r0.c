/*
 * gesummv.c
 *
 * Computes   y = alpha * A * x + beta * B * x
 *
 * Memory layout
 * -------------
 *   A, B : n x n matrices, row-major, element (i, j) at index i*n + j
 *   tmp  : vector of length n, scratch space (its contents on exit do not
 *          matter), here used to hold A*x
 *   x    : input vector of length n
 *   y    : output vector of length n (initial contents undefined)
 *
 * No two arrays overlap.  n >= 1.
 */

void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    long i, j;

    for (i = 0; i < n; ++i) {
        const double *Ai = A + i * n;
        const double *Bi = B + i * n;
        double s = 0.0;                 /* (A x) i */
        double t = 0.0;                 /* (B x) i */

        for (j = 0; j < n; ++j) {
            s += Ai[j] * x[j];
            t += Bi[j] * x[j];
        }

        tmp[i] = s;                     /* optional intermediate A*x      */
        y[i]   = alpha * s + beta * t;
    }
}
