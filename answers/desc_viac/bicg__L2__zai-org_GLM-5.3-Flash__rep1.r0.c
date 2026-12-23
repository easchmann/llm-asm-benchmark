#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    /* q = A p */
    for (i = 0; i < n; i++) {
        q[i] = 0.0;
    }
    for (i = 0; i < n; i++) {
        const double *row = A + (long)i * m;
        double acc = 0.0;
        for (j = 0; j < m; j++) {
            acc += row[j] * p[j];
        }
        q[i] = acc;
    }

    /* s = A^T r */
    for (j = 0; j < m; j++) {
        s[j] = 0.0;
    }
    for (i = 0; i < n; i++) {
        const double *row = A + (long)i * m;
        double ri = r[i];
        for (j = 0; j < m; j++) {
            s[j] += row[j] * ri;
        }
    }
}
