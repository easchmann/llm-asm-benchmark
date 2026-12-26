#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long nn = n * n;
    
    for (long t = 0; t < tsteps; t++) {
        // First half step: compute B from A
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                for (long k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double aik = A[idx];
                    double aip1jk = A[idx + nn];   // i+1
                    double aim1jk = A[idx - nn];   // i-1
                    double aijp1k = A[idx + n];    // j+1
                    double aijm1k = A[idx - n];    // j-1
                    double aijkp1 = A[idx + 1];    // k+1
                    double aijkm1 = A[idx - 1];    // k-1
                    
                    double laplacian = (aip1jk - 2.0 * aik + aim1jk)
                                     + (aijp1k - 2.0 * aik + aijm1k)
                                     + (aijkp1 - 2.0 * aik + aijkm1);
                    
                    B[idx] = aik + 0.125 * laplacian;
                }
            }
        }
        
        // Second half step: compute A from B
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                for (long k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double bik = B[idx];
                    double bip1jk = B[idx + nn];   // i+1
                    double bim1jk = B[idx - nn];   // i-1
                    double bijp1k = B[idx + n];    // j+1
                    double bijm1k = B[idx - n];    // j-1
                    double bijkp1 = B[idx + 1];    // k+1
                    double bijkm1 = B[idx - 1];    // k-1
                    
                    double laplacian = (bip1jk - 2.0 * bik + bim1jk)
                                     + (bijp1k - 2.0 * bik + bijm1k)
                                     + (bijkp1 - 2.0 * bik + bijkm1);
                    
                    A[idx] = bik + 0.125 * laplacian;
                }
            }
        }
    }
}
