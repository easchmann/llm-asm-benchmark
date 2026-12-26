#include <math.h>
#include <stddef.h>

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    const double one_third = 1.0 / 3.0;

    for (long t = 0; t < tsteps; t++) {
        /* B[1 .. n-2] from A[0 .. n-1] */
        for (long i = 1; i < n - 1; i++)
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;

        /* A[1 .. n-2] from B[0 .. n-1] */
        for (long i = 1; i < n - 1; i++)
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
    }

    /* Suppress unused warning risk; one_third kept for clarity of intent. */
    (void)one_third;
}
