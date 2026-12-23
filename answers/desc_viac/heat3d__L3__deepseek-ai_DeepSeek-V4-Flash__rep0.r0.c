#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    const long n2 = n * n;
    const double factor = 0.125;
    
    for (long t = 0; t < tsteps; ++t) {
        // A -> B
        for (long i = 1; i < n-1; ++i) {
            for (long j = 1; j < n-1; ++j) {
                long base = (i*n + j)*n;
                for (long k = 1; k < n-1; ++k) {
                    long idx = base + k;
                    double center = A[idx];
                    double sum = (A[idx - 1] + A[idx + 1] - 2.0*center)
                               + (A[idx - n] + A[idx + n] - 2.0*center)
                               + (A[idx - n2] + A[idx + n2] - 2.0*center);
                    B[idx] = center + factor * sum;
                }
            }
        }
        // B -> A
        for (long i = 1; i < n-1; ++i) {
            for (long j = 1; j < n-1; ++j) {
                long base = (i*n + j)*n;
                for (long k = 1; k < n-1; ++k) {
                    long idx = base + k;
                    double center = B[idx];
                    double sum = (B[idx - 1] + B[idx + 1] - 2.0*center)
                               + (B[idx - n] + B[idx + n] - 2.0*center)
                               + (B[idx - n2] + B[idx + n2] - 2.0*center);
                    A[idx] = center + factor * sum;
                }
            }
        }
    }
}
