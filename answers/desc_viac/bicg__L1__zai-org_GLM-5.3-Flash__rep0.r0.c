#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    for (long j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    for (long i = 0; i < n; i++) {
        const double *row = A + (size_t)i * (size_t)m;
        double qsum = 0.0;
        const double ri = r[i];
        for (long j = 0; j < m; j++) {
            qsum += row[j] * p[j];
            s[j] += ri * row[j];
        }
        q[i] = qsum;
    }
}
