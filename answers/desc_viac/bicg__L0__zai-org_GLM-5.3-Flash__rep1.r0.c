#include <stddef.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    for (long i = 0; i < m; i++)
        s[i] = 0.0;

    for (long i = 0; i < n; i++) {
        q[i] = 0.0;
        const double ri = r[i];
        const double *row = A + (long)((size_t)i * (size_t)m);
        double qi = 0.0;
        for (long j = 0; j < m; j++) {
            const double aij = row[j];
            s[j] += ri * aij;
            qi += aij * p[j];
        }
        q[i] = qi;
    }
}
