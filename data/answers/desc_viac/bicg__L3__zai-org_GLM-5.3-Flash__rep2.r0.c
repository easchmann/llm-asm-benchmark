#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    /* s = A^T * r : s has m elements */
    for (j = 0; j < m; j++) {
        s[j] = 0.0;
    }
    for (i = 0; i < n; i++) {
        double ri = r[i];
        const double *row = A + (long)i * m;
        for (j = 0; j < m; j++) {
            s[j] += row[j] * ri;
        }
    }

    /* q = A * p : q has n elements */
    for (i = 0; i < n; i++) {
        const double *row = A + (long)i * m;
        double acc = 0.0;
        for (j = 0; j < m; j++) {
            acc += row[j] * p[j];
        }
        q[i] = acc;
    }
}
