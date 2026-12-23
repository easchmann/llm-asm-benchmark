#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Initialize s to zero
    for (long j = 0; j < m; j++) {
        s[j] = 0.0;
    }
    
    // Process each row
    for (long i = 0; i < n; i++) {
        const double *row = A + i * m;
        double sum = 0.0;
        // Compute q[i] and accumulate into s
        for (long j = 0; j < m; j++) {
            double a_ij = row[j];
            sum += a_ij * p[j];
            s[j] += r[i] * a_ij;
        }
        q[i] = sum;
    }
}
