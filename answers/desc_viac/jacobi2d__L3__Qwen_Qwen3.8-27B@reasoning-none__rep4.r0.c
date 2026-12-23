#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    long i, j, t;
    
    for (t = 0; t < tsteps; t++) {
        // Compute B from A for interior points
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                double aij = A[i * n + j];
                double aleft = A[i * n + (j - 1)];
                double aright = A[i * n + (j + 1)];
                double aup = A[(i - 1) * n + j];
                double adown = A[(i + 1) * n + j];
                B[i * n + j] = 0.2 * (aij + aleft + aright + aup + adown);
            }
        }
        
        // Compute A from B for interior points
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                double bij = B[i * n + j];
                double bleft = B[i * n + (j - 1)];
                double bright = B[i * n + (j + 1)];
                double bup = B[(i - 1) * n + j];
                double bdown = B[(i + 1) * n + j];
                A[i * n + j] = 0.2 * (bij + bleft + bright + bup + bdown);
            }
        }
    }
}
