#include <math.h>

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    long step;
    long i;
    for (step = 0; step < tsteps; step++) {
        /* First half-sweep: compute interior of B from A */
        for (i = 1; i <= n - 2; i++) {
            B[i] = 0.5 * (B[i] + 0.5 * (A[i - 1] + A[i + 1]));
        }
        /* Second half-sweep: compute interior of A from B */
        for (i = 1; i <= n - 2; i++) {
            A[i] = 0.5 * (A[i] + 0.5 * (B[i - 1] + B[i + 1]));
        }
    }
}
