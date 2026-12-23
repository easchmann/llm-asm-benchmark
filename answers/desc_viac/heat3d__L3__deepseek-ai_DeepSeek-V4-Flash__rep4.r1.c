#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    const long n2 = n * n;
    const double factor = 0.125;
    
    for (long t = 0; t < tsteps; t++) {
        // B = A + 0.125 * (second difference in each direction)
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                const long base = i * n2 + j * n;
                for (long k = 1; k < n - 1; k++) {
                    double val = A[base + k] + factor * (
                        A[(i-1)*n2 + j*n + k] - 2.0 * A[base + k] + A[(i+1)*n2 + j*n + k] +
                        A[i*n2 + (j-1)*n + k] - 2.0 * A[base + k] + A[i*n2 + (j+1)*n + k] +
                        A[i*n2 + j*n + (k-1)] - 2.0 * A[base + k] + A[i*n2 + j*n + (k+1)]
                    );
                    B[base + k] = val;
                }
            }
        }
        // A = B + 0.125 * (second difference in each direction)
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                const long base = i * n2 + j * n;
                for (long k = 1; k < n - 1; k++) {
                    double val = B[base + k] + factor * (
                        B[(i-1)*n2 + j*n + k] - 2.0 * B[base + k] + B[(i+1)*n2 + j*n + k] +
                        B[i*n2 + (j-1)*n + k] - 2.0 * B[base + k] + B[i*n2 + (j+1)*n + k] +
                        B[i*n2 + j*n + (k-1)] - 2.0 * B[base + k] + B[i*n2 + j*n + (k+1)]
                    );
                    A[base + k] = val;
                }
            }
        }
    }
}
