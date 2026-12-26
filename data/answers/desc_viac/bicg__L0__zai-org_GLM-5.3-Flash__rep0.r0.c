#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    long i, j;

    for (i = 0; i < m; i++)
        s[i] = 0.0;

    for (i = 0; i < n; i++) {
        const double ri = r[i];
        double qi = 0.0;
        const double *row = A + i * m;

        for (j = 0; j < m; j++) {
            s[j] += ri * row[j];
            qi += row[j] * p[j];
        }

        q[i] = qi;
    }
}
