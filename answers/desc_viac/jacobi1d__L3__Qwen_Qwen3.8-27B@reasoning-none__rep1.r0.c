#include <math.h>

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    for (long step = 0; step < tsteps; step++) {
        /* First sub-iteration: update interior of B using A */
        for (long i = 1; i < n - 1; i++) {
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
        }
        /* Second sub-iteration: update interior of A using B */
        for (long i = 1; i < n - 1; i++) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
        }
    }
}
