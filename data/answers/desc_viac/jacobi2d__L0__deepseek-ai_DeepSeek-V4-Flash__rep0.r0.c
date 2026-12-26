```c
#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    for (long t = 0; t < tsteps; t++) {
        // First sweep: compute B from A
        for (long i = 1; i < n - 1; i++) {
            long row = i * n;
            long rowm = (i - 1) * n;
            long rowp = (i + 1) * n;
            for (long j = 1; j < n - 1; j++) {
                B[row + j] = 0.2 * (A[row + j] + A[row + j - 1] + A[row + j + 1]
                                    + A[rowp + j] + A[rowm + j]);
            }
        }
        // Second sweep: compute A from B
        for (long i = 1; i < n - 1; i++) {
            long row = i * n;
            long rowm = (i - 1) * n;
            long rowp = (i + 1) * n;
            for (long j = 1; j < n - 1; j++) {
                A[row + j] = 0.2 * (B[row + j] + B[row + j - 1] + B[row + j + 1]
                                    + B[rowp + j] + B[rowm + j]);
            }
        }
    }
}
