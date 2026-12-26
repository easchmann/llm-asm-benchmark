#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    long i, j, step;
    long stride = n;

    for (step = 0; step < tsteps; step++) {
        /* B[i][j] from A */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                double center = A[i * stride + j];
                double left   = A[i * stride + (j - 1)];
                double right  = A[i * stride + (j + 1)];
                double up     = A[(i - 1) * stride + j];
                double down   = A[(i + 1) * stride + j];
                B[i * stride + j] = 0.2 * (center + left + right + up + down);
            }
        }

        /* A[i][j] from B */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                double center = B[i * stride + j];
                double left   = B[i * stride + (j - 1)];
                double right  = B[i * stride + (j + 1)];
                double up     = B[(i - 1) * stride + j];
                double down   = B[(i + 1) * stride + j];
                A[i * stride + j] = 0.2 * (center + left + right + up + down);
            }
        }
    }
}
