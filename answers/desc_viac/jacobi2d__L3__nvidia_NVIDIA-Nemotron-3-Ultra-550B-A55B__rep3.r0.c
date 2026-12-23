#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    for (long step = 0; step < tsteps; step++) {
        /* Update B from A */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                double sum = A[i * n + j] +
                             A[(i - 1) * n + j] +
                             A[(i + 1) * n + j] +
                             A[i * n + (j - 1)] +
                             A[i * n + (j + 1)];
                B[i * n + j] = 0.2 * sum;
            }
        }
        /* Update A from B */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                double sum = B[i * n + j] +
                             B[(i - 1) * n + j] +
                             B[(i + 1) * n + j] +
                             B[i * n + (j - 1)] +
                             B[i * n + (j + 1)];
                A[i * n + j] = 0.2 * sum;
            }
        }
    }
}
