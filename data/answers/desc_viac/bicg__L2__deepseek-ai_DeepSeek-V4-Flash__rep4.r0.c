#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Compute q = A * p (n x m matrix times m-vector => n-vector)
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        const double *row = A + i * m;
        for (long j = 0; j < m; j++) {
            sum += row[j] * p[j];
        }
        q[i] = sum;
    }
    
    // Compute s = A^T * r (m x n matrix times n-vector => m-vector)
    // Since A is n x m row-major, A^T is m x n column-major in terms of original indices.
    for (long j = 0; j < m; j++) {
        double sum = 0.0;
        for (long i = 0; i < n; i++) {
            sum += A[i * m + j] * r[i];
        }
        s[j] = sum;
    }
}
