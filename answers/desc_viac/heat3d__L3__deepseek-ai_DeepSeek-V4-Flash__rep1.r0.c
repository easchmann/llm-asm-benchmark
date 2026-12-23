#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    const long n2 = n * n;
    const double factor = 0.125;
    
    for (long t = 0; t < tsteps; ++t) {
        // Update B from A
        for (long i = 1; i < n - 1; ++i) {
            const long i_n2 = i * n2;
            for (long j = 1; j < n - 1; ++j) {
                const long idx = i_n2 + j * n;
                for (long k = 1; k < n - 1; ++k) {
                    const long p = idx + k;
                    B[p] = A[p] + factor * (
                        (A[p - n2] + A[p + n2]) +   // i-1, i+1
                        (A[p - n]  + A[p + n])  +   // j-1, j+1
                        (A[p - 1]  + A[p + 1])  -   // k-1, k+1
                        6.0 * A[p]                  // -2 per direction
                    );
                }
            }
        }
        
        // Update A from B
        for (long i = 1; i < n - 1; ++i) {
            const long i_n2 = i * n2;
            for (long j = 1; j < n - 1; ++j) {
                const long idx = i_n2 + j * n;
                for (long k = 1; k < n - 1; ++k) {
                    const long p = idx + k;
                    A[p] = B[p] + factor * (
                        (B[p - n2] + B[p + n2]) +   // i-1, i+1
                        (B[p - n]  + B[p + n])  +   // j-1, j+1
                        (B[p - 1]  + B[p + 1])  -   // k-1, k+1
                        6.0 * B[p]
                    );
                }
            }
        }
    }
}
