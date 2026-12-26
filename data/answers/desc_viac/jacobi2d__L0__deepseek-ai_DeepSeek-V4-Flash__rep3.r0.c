```c
#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    long i, j, t;
    for (t = 0; t < tsteps; t++) {
        for (i = 1; i < n - 1; i++) {
            long row = i * n;
            for (j = 1; j < n - 1; j++) {
                B[row + j] = 0.2 * (A[row + j] + A[row + j - 1] + A[row + j + 1]
                                    + A[(i + 1) * n + j] + A[(i - 1) * n + j]);
            }
        }
        for (i = 1; i < n - 1; i++) {
            long row = i * n;
            for (j = 1; j < n - 1; j++) {
                A[row + j] = 0.2 * (B[row + j] + B[row + j - 1] + B[row + j + 1]
                                    + B[(i + 1) * n + j] + B[(i - 1) * n + j]);
            }
        }
    }
}
