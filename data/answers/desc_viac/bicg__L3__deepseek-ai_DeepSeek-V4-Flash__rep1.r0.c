```c
#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Compute s = A^T * r, where A is n x m (row-major)
    for (long j = 0; j < m; j++) {
        double sum = 0.0;
        for (long i = 0; i < n; i++) {
            sum += A[i*m + j] * r[i];
        }
        s[j] = sum;
    }
    
    // Compute q = A * p, where A is n x m (row-major)
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < m; j++) {
            sum += A[i*m + j] * p[j];
        }
        q[i] = sum;
    }
}
