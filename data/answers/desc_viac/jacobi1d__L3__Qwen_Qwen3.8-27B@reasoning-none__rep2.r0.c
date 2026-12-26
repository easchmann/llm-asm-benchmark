#include <math.h>

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    for (long step = 0; step < tsteps; step++) {
        /* First half-step: update B interior from A */
        for (long i = 1; i < n - 1; i++) {
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
        }
        /* Second half-step: update A interior from B */
        for (long i = 1; i < n - 1; i++) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
        }
    }
}
