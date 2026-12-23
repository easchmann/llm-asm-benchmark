#include <math.h>

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    long i;
    long t;

    for (t = 0; t < tsteps; t++) {
        /* Update B's interior from A (first half-sweep). */
        for (i = 1; i < n - 1; i++) {
            B[i] = 0.33333333333333333333 * (A[i - 1] + A[i] + A[i + 1]);
        }

        /* Update A's interior from the new B (second half-sweep). */
        for (i = 1; i < n - 1; i++) {
            A[i] = 0.33333333333333333333 * (B[i - 1] + B[i] + B[i + 1]);
        }
    }
}
