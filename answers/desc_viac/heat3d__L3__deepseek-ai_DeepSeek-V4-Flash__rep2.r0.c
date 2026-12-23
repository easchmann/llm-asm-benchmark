#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    const long n2 = n * n;
    const double coeff = 0.125;
    
    for (long t = 0; t < tsteps; ++t) {
        // A -> B
        for (long i = 1; i < n-1; ++i) {
            const long i_n2 = i * n2;
            for (long j = 1; j < n-1; ++j) {
                const long idx = i_n2 + j * n;
                for (long k = 1; k < n-1; ++k) {
                    const long p = idx + k;
                    double diff = 
                        (A[p-1] - 2.0*A[p] + A[p+1]) +      // x
                        (A[p-n] - 2.0*A[p] + A[p+n]) +      // y
                        (A[p-n2] - 2.0*A[p] + A[p+n2]);     // z
                    B[p] = A[p] + coeff * diff;
                }
            }
        }
        
        // B -> A
        for (long i = 1; i < n-1; ++i) {
            const long i_n2 = i * n2;
            for (long j = 1; j < n-1; ++j) {
                const long idx = i_n2 + j * n;
                for (long k = 1; k < n-1; ++k) {
                    const long p = idx + k;
                    double diff = 
                        (B[p-1] - 2.0*B[p] + B[p+1]) +      // x
                        (B[p-n] - 2.0*B[p] + B[p+n]) +      // y
                        (B[p-n2] - 2.0*B[p] + B[p+n2]);     // z
                    A[p] = B[p] + coeff * diff;
                }
            }
        }
    }
}
