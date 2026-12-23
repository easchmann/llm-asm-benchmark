#include <stddef.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    long t, i, j;
    const double c0 = 0.2;

    for (t = 0; t < tsteps; t++) {
        /* First sweep: B_{i,j} = 0.2 * (A_{i,j} + A_{i,j-1} + A_{i,j+1} + A_{i+1,j} + A_{i-1,j}) */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                B[i * n + j] = c0 * (A[i * n + j]
                                     + A[i * n + (j - 1)]
                                     + A[i * n + (j + 1)]
                                     + A[(i + 1) * n + j]
                                     + A[(i - 1) * n + j]);
            }
        }

        /* Second sweep: A_{i,j} = 0.2 * (B_{i,j} + B_{i,j-1} + B_{i,j+1} + B_{i+1,j} + B_{i-1,j}) */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                A[i * n + j] = c0 * (B[i * n + j]
                                     + B[i * n + (j - 1)]
                                     + B[i * n + (j + 1)]
                                     + B[(i + 1) * n + j]
                                     + B[(i - 1) * n + j]);
            }
        }
    }
}
