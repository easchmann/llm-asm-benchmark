#include <stddef.h>

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    /* Initialize s to zero */
    for (long j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    for (long i = 0; i < n; i++) {
        double qi = 0.0;
        const double ri = r[i];
        const double *row = A + (size_t)i * (size_t)m;
        for (long j = 0; j < m; j++) {
            double aij = row[j];
            qi += aij * p[j];
            s[j] += ri * aij;
        }
        q[i] = qi;
    }
}
