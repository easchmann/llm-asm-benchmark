#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    /* Initialize s to all zeros */
    for (j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    for (i = 0; i < n; i++) {
        double acc = 0.0;
        const double ri = r[i];
        const double *Ai = A + i * m;

        for (j = 0; j < m; j++) {
            acc += Ai[j] * p[j];
            s[j] += ri * Ai[j];
        }
        q[i] = acc;
    }
}
