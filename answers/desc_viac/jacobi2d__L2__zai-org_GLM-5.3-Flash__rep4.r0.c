#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    long i, j, t;

    for (t = 0; t < tsteps; t++) {
        /* First sweep: compute B from A */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                B[i * n + j] = 0.2 * (A[i * n + j]
                                    + A[i * n + (j - 1)]
                                    + A[i * n + (j + 1)]
                                    + A[(i + 1) * n + j]
                                    + A[(i - 1) * n + j]);
            }
        }

        /* Second sweep: compute A from the freshly computed B */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                A[i * n + j] = 0.2 * (B[i * n + j]
                                    + B[i * n + (j - 1)]
                                    + B[i * n + (j + 1)]
                                    + B[(i + 1) * n + j]
                                    + B[(i - 1) * n + j]);
            }
        }
    }
}
