#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Initialize s to zero
    for (long j = 0; j < m; j++) {
        s[j] = 0.0;
    }
    
    // Process each row of A
    for (long i = 0; i < n; i++) {
        const double *row = A + i * m;
        double sum = 0.0;
        
        // First compute q[i] = sum_j A[i][j] * p[j]
        for (long j = 0; j < m; j++) {
            sum += row[j] * p[j];
        }
        q[i] = sum;
        
        // Then add r[i] * A[i][j] to each s[j]
        double factor = r[i];
        for (long j = 0; j < m; j++) {
            s[j] += factor * row[j];
        }
    }
}
