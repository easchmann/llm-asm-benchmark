#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    long i, j, t;

    for (t = 0; t < tsteps; t++) {
        /* Update interior of B from A */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                double val = A[i * n + j];
                val += A[i * n + j - 1];
                val += A[i * n + j + 1];
                val += A[(i - 1) * n + j];
                val += A[(i + 1) * n + j];
                B[i * n + j] = 0.2 * val;
            }
        }

        /* Update interior of A from B */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                double val = B[i * n + j];
                val += B[i * n + j - 1];
                val += B[i * n + j + 1];
                val += B[(i - 1) * n + j];
                val += B[(i + 1) * n + j];
                A[i * n + j] = 0.2 * val;
            }
        }
    }
}
