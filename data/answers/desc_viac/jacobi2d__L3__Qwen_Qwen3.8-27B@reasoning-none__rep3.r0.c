#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    long i, j, step;
    for (step = 0; step < tsteps; step++) {
        /* First half: update B from A for interior points */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                double val = A[i * n + j];
                val += A[i * n + j - 1];      /* left */
                val += A[i * n + j + 1];      /* right */
                val += A[(i - 1) * n + j];    /* up */
                val += A[(i + 1) * n + j];    /* down */
                B[i * n + j] = 0.2 * val;
            }
        }
        
        /* Second half: update A from B for interior points */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                double val = B[i * n + j];
                val += B[i * n + j - 1];      /* left */
                val += B[i * n + j + 1];      /* right */
                val += B[(i - 1) * n + j];    /* up */
                val += B[(i + 1) * n + j];    /* down */
                A[i * n + j] = 0.2 * val;
            }
        }
    }
}
