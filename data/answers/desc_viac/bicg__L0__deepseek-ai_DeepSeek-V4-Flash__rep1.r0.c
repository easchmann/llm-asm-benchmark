#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Initialize s to zero
    for (long i = 0; i < m; i++) {
        s[i] = 0.0;
    }
    
    // Compute q and accumulate s
    for (long i = 0; i < n; i++) {
        q[i] = 0.0;
        const double ri = r[i];
        const double *row = A + i * m;
        for (long j = 0; j < m; j++) {
            double aij = row[j];
            s[j] += ri * aij;
            q[i] += aij * p[j];
        }
    }
}
