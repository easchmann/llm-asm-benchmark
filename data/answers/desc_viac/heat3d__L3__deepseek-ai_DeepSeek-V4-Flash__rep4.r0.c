#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    const long n2 = n * n;
    const double factor = 0.125;
    
    for (long t = 0; t < tsteps; t++) {
        // B = A + 0.125 * (second difference in each direction)
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                const long base = i * n2 + j * n;
                const long i_n = (i - 1) * n2;
                const long i_p = (i + 1) * n2;
                const long j_n = j - 1;
                const long j_p = j + 1;
                for (long k = 1; k < n - 1; k++) {
                    double val = A[base + k] + factor * (
                        A[i_n + j * n + k] - 2.0 * A[base + k] + A[i_p + j * n + k] +
                        A[base + j_n * n + k] - 2.0 * A[base + k] + A[base + j_p * n + k] +
                        A[base + j * n + (k - 1)] - 2.0 * A[base + k] + A[base + j * n + (k + 1)]
                    );
                    B[base + k] = val;
                }
            }
        }
        // A = B + 0.125 * (second difference in each direction)
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                const long base = i * n2 + j * n;
                const long i_n = (i - 1) * n2;
                const long i_p = (i + 1) * n2;
                const long j_n = j - 1;
                const long j_p = j + 1;
                for (long k = 1; k < n - 1; k++) {
                    double val = B[base + k] + factor * (
                        B[i_n + j * n + k] - 2.0 * B[base + k] + B[i_p + j * n + k] +
                        B[base + j_n * n + k] - 2.0 * B[base + k] + B[base + j_p * n + k] +
                        B[base + j * n + (k - 1)] - 2.0 * B[base + k] + B[base + j * n + (k + 1)]
                    );
                    A[base + k] = val;
                }
            }
        }
    }
}
