#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /* s = A^T r: s[j] = sum over i of A[i][j] * r[i] */
    for (long j = 0; j < m; j++) {
        double sum = 0.0;
        for (long i = 0; i < n; i++) {
            sum += A[i * m + j] * r[i];
        }
        s[j] = sum;
    }

    /* q = A p: q[i] = sum over j of A[i][j] * p[j] */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < m; j++) {
            sum += A[i * m + j] * p[j];
        }
        q[i] = sum;
    }
}
