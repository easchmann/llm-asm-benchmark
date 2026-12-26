#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    /* Initialize s[j] = 0 for all j in [0, m) */
    for (long j = 0; j < m; j++)
        s[j] = 0.0;

    for (long i = 0; i < n; i++) {
        const double ri = r[i];
        const double *Ai = A + (long)((size_t)i * (size_t)m);

        double qi = 0.0;
        for (long j = 0; j < m; j++) {
            s[j] += ri * Ai[j];
            qi += Ai[j] * p[j];
        }
        q[i] = qi;
    }
}
