```c
#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    long i, j, t;
    long n_minus_1 = n - 1;
    
    for (t = 0; t < tsteps; t++) {
        // Update B from A
        for (i = 1; i < n_minus_1; i++) {
            long row_off = i * n;
            for (j = 1; j < n_minus_1; j++) {
                B[row_off + j] = 0.2 * (A[row_off + j] + A[row_off + j - 1] + A[row_off + j + 1] +
                                       A[(i + 1) * n + j] + A[(i - 1) * n + j]);
            }
        }
        // Update A from B
        for (i = 1; i < n_minus_1; i++) {
            long row_off = i * n;
            for (j = 1; j < n_minus_1; j++) {
                A[row_off + j] = 0.2 * (B[row_off + j] + B[row_off + j - 1] + B[row_off + j + 1] +
                                       B[(i + 1) * n + j] + B[(i - 1) * n + j]);
            }
        }
    }
}
