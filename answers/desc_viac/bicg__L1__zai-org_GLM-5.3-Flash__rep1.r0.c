#include <stddef.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /* Initialize s to zero (output only) */
    for (long j = 0; j < m; j++) {
        s[j] = 0.0;
    }

    for (long i = 0; i < n; i++) {
        const double *row = A + (size_t)i * (size_t)m;

        /* q[i] = sum_j A[i][j] * p[j] */
        double qi = 0.0;
        for (long j = 0; j < m; j++) {
            qi += row[j] * p[j];
        }
        q[i] = qi;

        /* s[j] += r[i] * A[i][j] */
        double ri = r[i];
        for (long j = 0; j < m; j++) {
            s[j] += ri * row[j];
        }
    }
}
