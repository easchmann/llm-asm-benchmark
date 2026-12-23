#include <math.h>

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    long i, t;

    for (t = 0; t < tsteps; t++) {
        /* B[i] <- average of A[i-1], A[i], A[i+1] */
        for (i = 1; i <= n - 2; i++) {
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
        }
        /* A[i] <- average of B[i-1], B[i], B[i+1] */
        for (i = 1; i <= n - 2; i++) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
        }
    }
}
