#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    if (n < 3 || tsteps < 1) return;
    
    for (long t = 0; t < tsteps; t++) {
        // Compute B from A
        for (long i = 1; i < n-1; i++) {
            long rowA = i * n;
            long rowB = i * n;
            for (long j = 1; j < n-1; j++) {
                B[rowB + j] = 0.2 * (A[rowA + j] + A[rowA + j-1] + 
                                     A[rowA + j+1] + A[rowA + n + j] + 
                                     A[rowA - n + j]);
            }
        }
        
        // Compute A from B
        for (long i = 1; i < n-1; i++) {
            long rowA = i * n;
            long rowB = i * n;
            for (long j = 1; j < n-1; j++) {
                A[rowA + j] = 0.2 * (B[rowB + j] + B[rowB + j-1] + 
                                     B[rowB + j+1] + B[rowB + n + j] + 
                                     B[rowB - n + j]);
            }
        }
    }
}
