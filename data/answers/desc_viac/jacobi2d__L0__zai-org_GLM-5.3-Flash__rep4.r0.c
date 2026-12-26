#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    long i, j, t;
    const double c = 0.2;
    const long ni = n - 1;   /* last valid index */
    const long nj = n - 2;   /* last interior column index */

    for (t = 0; t < tsteps; t++) {

        /* B = 5-point stencil of A (interior only) */
        for (i = 1; i < ni; i++) {
            const double *Am1 = A + (i - 1) * n;
            const double *A00 = A +  i      * n;
            const double *Ap1 = A + (i + 1) * n;
            double *Brow      = B +  i      * n;
            for (j = 1; j <= nj; j++)
                Brow[j] = c * (A00[j] + A00[j - 1] + A00[j + 1]
                               + Ap1[j] + Am1[j]);
        }

        /* A = 5-point stencil of B (interior only) */
        for (i = 1; i < ni; i++) {
            const double *Bm1 = B + (i - 1) * n;
            const double *B00 = B +  i      * n;
            const double *Bp1 = B + (i + 1) * n;
            double *Arow      = A +  i      * n;
            for (j = 1; j <= nj; j++)
                Arow[j] = c * (B00[j] + B00[j - 1] + B00[j + 1]
                               + Bp1[j] + Bm1[j]);
        }
    }
}
