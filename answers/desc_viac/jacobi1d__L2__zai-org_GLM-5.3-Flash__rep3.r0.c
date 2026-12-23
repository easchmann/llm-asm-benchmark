#include <stddef.h>

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        /* First half-step: B = stencil(A) on interior points */
        for (long i = 1; i <= n - 2; i++) {
            B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
        }
        /* Second half-step: A = stencil(B) on interior points */
        for (long i = 1; i <= n - 2; i++) {
            A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
        }
    }
}
