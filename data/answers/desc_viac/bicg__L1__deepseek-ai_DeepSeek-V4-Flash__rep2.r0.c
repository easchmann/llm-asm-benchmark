#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Initialize s to zero
    for (long j = 0; j < m; ++j) {
        s[j] = 0.0;
    }
    
    // Process each row
    for (long i = 0; i < n; ++i) {
        const double* row = A + i * m;
        double sum = 0.0;
        for (long j = 0; j < m; ++j) {
            sum += row[j] * p[j];
        }
        q[i] = sum;
        
        double ri = r[i];
        for (long j = 0; j < m; ++j) {
            s[j] += ri * row[j];
        }
    }
}
