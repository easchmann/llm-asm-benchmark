#include <math.h>

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    long i, t;

    for (t = 0; t < tsteps; t++) {
        /* First stencil pass: compute B from A */
        for (i = 1; i < n - 1; i++) {
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3;
        }

        /* Second stencil pass: compute A from B */
        for (i = 1; i < n - 1; i++) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3;
        }
    }
}
