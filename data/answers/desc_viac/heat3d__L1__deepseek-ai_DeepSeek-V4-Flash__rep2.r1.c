#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long slice = n * n;
    
    for (long t = 0; t < tsteps; t++) {
        // Update B from A
        for (long i = 1; i < n-1; i++) {
            long iBase = i * slice;
            for (long j = 1; j < n-1; j++) {
                long idx = iBase + j * n;
                for (long k = 1; k < n-1; k++) {
                    long p = idx + k;
                    double c0 = A[p];
                    double diffX = A[p + 1] - 2.0 * c0 + A[p - 1];           // k direction
                    double diffY = A[idx + n + k] - 2.0 * c0 + A[idx - n + k]; // j direction
                    double diffZ = A[p + slice] - 2.0 * c0 + A[p - slice];    // i direction
                    B[p] = c0 + 0.125 * (diffX + diffY + diffZ);
                }
            }
        }
        
        // Update A from B
        for (long i = 1; i < n-1; i++) {
            long iBase = i * slice;
            for (long j = 1; j < n-1; j++) {
                long idx = iBase + j * n;
                for (long k = 1; k < n-1; k++) {
                    long p = idx + k;
                    double c0 = B[p];
                    double diffX = B[p + 1] - 2.0 * c0 + B[p - 1];           // k direction
                    double diffY = B[idx + n + k] - 2.0 * c0 + B[idx - n + k]; // j direction
                    double diffZ = B[p + slice] - 2.0 * c0 + B[p - slice];    // i direction
                    A[p] = c0 + 0.125 * (diffX + diffY + diffZ);
                }
            }
        }
    }
}
