```c
#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Compute s = A^T * r
    for (long i = 0; i < m; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            // A[j*m + i] is element (j, i) of the original matrix
            sum += A[j*m + i] * r[j];
        }
        s[i] = sum;
    }
    
    // Compute q = A * p
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < m; j++) {
            // A[i*m + j] is element (i, j) of the original matrix
            sum += A[i*m + j] * p[j];
        }
        q[i] = sum;
    }
}
