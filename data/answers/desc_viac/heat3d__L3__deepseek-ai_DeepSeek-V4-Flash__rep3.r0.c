#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k, t;
    long n2 = n * n;
    long inner = n - 2;
    
    // For each time step
    for (t = 0; t < tsteps; t++) {
        // Update B from A
        for (i = 1; i <= inner; i++) {
            long ni = i * n2;
            for (j = 1; j <= inner; j++) {
                long nij = ni + j * n;
                for (k = 1; k <= inner; k++) {
                    long idx = nij + k;
                    B[idx] = A[idx] + 0.125 * (
                        (A[idx - 1] - 2.0 * A[idx] + A[idx + 1]) +
                        (A[idx - n] - 2.0 * A[idx] + A[idx + n]) +
                        (A[idx - n2] - 2.0 * A[idx] + A[idx + n2])
                    );
                }
            }
        }
        
        // Update A from B
        for (i = 1; i <= inner; i++) {
            long ni = i * n2;
            for (j = 1; j <= inner; j++) {
                long nij = ni + j * n;
                for (k = 1; k <= inner; k++) {
                    long idx = nij + k;
                    A[idx] = B[idx] + 0.125 * (
                        (B[idx - 1] - 2.0 * B[idx] + B[idx + 1]) +
                        (B[idx - n] - 2.0 * B[idx] + B[idx + n]) +
                        (B[idx - n2] - 2.0 * B[idx] + B[idx + n2])
                    );
                }
            }
        }
    }
}
