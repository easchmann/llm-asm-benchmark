#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Initialize s to zero
    for (long i = 0; i < m; i++) {
        s[i] = 0.0;
    }
    
    // Main loop over rows of A
    for (long i = 0; i < n; i++) {
        q[i] = 0.0;
        const double *row = A + i * m;
        double r_i = r[i];
        
        for (long j = 0; j < m; j++) {
            double a_val = row[j];
            s[j] += r_i * a_val;
            q[i] += a_val * p[j];
        }
    }
}
