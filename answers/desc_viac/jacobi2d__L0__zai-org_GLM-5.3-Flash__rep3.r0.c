#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        /* B <- stencil(A) : only interior elements, borders of B stay fixed */
        for (long i = 1; i < n - 1; i++) {
            double *rowA   = A + i * n;
            double *rowAup = A + (i - 1) * n;
            double *rowAdn = A + (i + 1) * n;
            double *rowB   = B + i * n;
            for (long j = 1; j < n - 1; j++)
                rowB[j] = 0.2 * (rowA[j] + rowA[j - 1] + rowA[j + 1]
                                 + rowAdn[j] + rowAup[j]);
        }

        /* A <- stencil(B) : only interior elements, borders of A stay fixed */
        for (long i = 1; i < n - 1; i++) {
            double *rowB   = B + i * n;
            double *rowBup = B + (i - 1) * n;
            double *rowBdn = B + (i + 1) * n;
            double *rowA   = A + i * n;
            for (long j = 1; j < n - 1; j++)
                rowA[j] = 0.2 * (rowB[j] + rowB[j - 1] + rowB[j + 1]
                                 + rowBdn[j] + rowBup[j]);
        }
    }
}
