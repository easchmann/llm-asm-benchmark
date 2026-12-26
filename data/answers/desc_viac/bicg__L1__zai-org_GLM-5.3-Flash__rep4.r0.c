#include <stddef.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    /* Initialize s to zero */
    for (j = 0; j < m; ++j) {
        s[j] = 0.0;
    }

    for (i = 0; i < n; ++i) {
        const double *Ai = A + (size_t)i * (size_t)m;
        const double ri = r[i];
        double qi = 0.0;

        for (j = 0; j < m; ++j) {
            double aij = Ai[j];
            qi += aij * p[j];
            s[j] += ri * aij;
        }

        q[i] = qi;
    }
}
