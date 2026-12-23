#include <stddef.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    /* s = A^T r : s[j] = sum_i A[i*m + j] * r[i] */
    for (j = 0; j < m; j++) {
        s[j] = 0.0;
    }
    for (i = 0; i < n; i++) {
        double ri = r[i];
        const double *row = A + i * m;
        for (j = 0; j < m; j++) {
            s[j] += row[j] * ri;
        }
    }

    /* q = A p : q[i] = sum_j A[i*m + j] * p[j] */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        const double *row = A + i * m;
        for (j = 0; j < m; j++) {
            sum += row[j] * p[j];
        }
        q[i] = sum;
    }
}
