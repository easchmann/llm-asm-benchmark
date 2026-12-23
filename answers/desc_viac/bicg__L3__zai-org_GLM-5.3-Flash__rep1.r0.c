#include <stddef.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    /* s = A^T * r : initialize s to zero */
    for (j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    for (i = 0; i < n; i++) {
        const double *row = &A[i * m];
        double ri = r[i];

        /* q = A * p */
        double qi = 0.0;
        for (j = 0; j < m; j++) {
            qi += row[j] * p[j];
            s[j] += row[j] * ri;
        }
        q[i] = qi;
    }
}
