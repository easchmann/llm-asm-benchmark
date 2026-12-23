#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (long i = 1; i <= n - 2; i++) {
            const long row = i * n;
            for (long j = 1; j <= n - 2; j++) {
                B[row + j] = 0.2 * (A[row + j]
                                  + A[row + j - 1]
                                  + A[row + j + 1]
                                  + A[(i - 1) * n + j]
                                  + A[(i + 1) * n + j]);
            }
        }

        /* Update A from B */
        for (long i = 1; i <= n - 2; i++) {
            const long row = i * n;
            for (long j = 1; j <= n - 2; j++) {
                A[row + j] = 0.2 * (B[row + j]
                                  + B[row + j - 1]
                                  + B[row + j + 1]
                                  + B[(i - 1) * n + j]
                                  + B[(i + 1) * n + j]);
            }
        }
    }
}
