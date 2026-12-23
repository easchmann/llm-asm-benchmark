#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    const long sz = n * n * n;
    const long innersize = n - 2;
    
    // We'll process one update from A to B, then from B to A.
    for (long t = 0; t < tsteps; t++) {
        // A -> B
        // Only iterate over interior indices [1, n-2] for each dimension.
        for (long i = 1; i <= n-2; i++) {
            for (long j = 1; j <= n-2; j++) {
                const long row_offset = i * n * n + j * n;
                // Skip k=0 and k=n-1 (boundary) from this loop
                for (long k = 1; k <= n-2; k++) {
                    long idx = row_offset + k;
                    double a_ijk = A[idx];
                    double d_i = A[idx + n*n] - 2.0 * a_ijk + A[idx - n*n];
                    double d_j = A[idx + n] - 2.0 * a_ijk + A[idx - n];
                    double d_k = A[idx + 1] - 2.0 * a_ijk + A[idx - 1];
                    B[idx] = a_ijk + 0.125 * (d_i + d_j + d_k);
                }
            }
        }

        // B -> A
        for (long i = 1; i <= n-2; i++) {
            for (long j = 1; j <= n-2; j++) {
                const long row_offset = i * n * n + j * n;
                for (long k = 1; k <= n-2; k++) {
                    long idx = row_offset + k;
                    double b_ijk = B[idx];
                    double d_i = B[idx + n*n] - 2.0 * b_ijk + B[idx - n*n];
                    double d_j = B[idx + n] - 2.0 * b_ijk + B[idx - n];
                    double d_k = B[idx + 1] - 2.0 * b_ijk + B[idx - 1];
                    A[idx] = b_ijk + 0.125 * (d_i + d_j + d_k);
                }
            }
        }
    }
}
