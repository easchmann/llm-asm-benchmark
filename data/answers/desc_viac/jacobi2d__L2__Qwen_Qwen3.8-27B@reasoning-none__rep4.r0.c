#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    long i, j, step;
    double val;

    for (step = 0; step < tsteps; step++) {
        /* First half: compute B from A for interior points */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                val = 0.2 * (A[i * n + j] + A[i * n + j - 1] + A[i * n + j + 1]
                             + A[(i + 1) * n + j] + A[(i - 1) * n + j]);
                B[i * n + j] = val;
            }
        }

        /* Second half: compute A from B for interior points */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                val = 0.2 * (B[i * n + j] + B[i * n + j - 1] + B[i * n + j + 1]
                             + B[(i + 1) * n + j] + B[(i - 1) * n + j]);
                A[i * n + j] = val;
            }
        }
    }
}
