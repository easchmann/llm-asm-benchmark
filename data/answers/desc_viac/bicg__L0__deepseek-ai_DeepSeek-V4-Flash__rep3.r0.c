#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Initialize s to zero
    for (long i = 0; i < m; i++) {
        s[i] = 0.0;
    }
    
    // Main computation
    for (long i = 0; i < n; i++) {
        q[i] = 0.0;
        const double *A_row = A + i * m;
        double r_i = r[i];
        
        for (long j = 0; j < m; j++) {
            double a_ij = A_row[j];
            s[j] += r_i * a_ij;
            q[i] += a_ij * p[j];
        }
    }
}
