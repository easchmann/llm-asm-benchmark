#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long interior = n - 2;
    long slice = n * n;
    long inner = n;
    
    for (long t = 0; t < tsteps; t++) {
        // Update B from A
        for (long i = 1; i <= interior; i++) {
            long iBase = i * slice;
            for (long j = 1; j <= interior; j++) {
                long idx = iBase + j * inner;
                long idxM1 = idx - inner;
                long idxP1 = idx + inner;
                for (long k = 1; k <= interior; k++) {
                    long p = idx + k;
                    long c0 = A[p];
                    double diffX = A[p + 1] - 2.0 * c0 + A[p - 1];
                    double diffY = A[idxP1 + k] - 2.0 * c0 + A[idxM1 + k];
                    double diffZ = A[p + inner] - 2.0 * c0 + A[p - inner];
                    B[p] = c0 + 0.125 * (diffX + diffY + diffZ);
                }
            }
        }
        
        // Update A from B
        for (long i = 1; i <= interior; i++) {
            long iBase = i * slice;
            for (long j = 1; j <= interior; j++) {
                long idx = iBase + j * inner;
                long idxM1 = idx - inner;
                long idxP1 = idx + inner;
                for (long k = 1; k <= interior; k++) {
                    long p = idx + k;
                    long c0 = B[p];
                    double diffX = B[p + 1] - 2.0 * c0 + B[p - 1];
                    double diffY = B[idxP1 + k] - 2.0 * c0 + B[idxM1 + k];
                    double diffZ = B[p + inner] - 2.0 * c0 + B[p - inner];
                    A[p] = c0 + 0.125 * (diffX + diffY + diffZ);
                }
            }
        }
    }
}
