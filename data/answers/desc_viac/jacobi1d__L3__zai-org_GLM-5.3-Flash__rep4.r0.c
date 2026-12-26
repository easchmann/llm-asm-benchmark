#include <math.h>

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (long i = 1; i < n - 1; i++) {
            B[i] = (A[i] + A[i - 1] + A[i + 1]) / 3.0;
        }

        /* Update A from B */
        for (long i = 1; i < n - 1; i++) {
            A[i] = (B[i] + B[i - 1] + B[i + 1]) / 3.0;
        }
    }
}
