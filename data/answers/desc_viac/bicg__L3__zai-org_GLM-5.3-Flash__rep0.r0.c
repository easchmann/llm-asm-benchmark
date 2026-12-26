#include <stddef.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /* s = A^T * r  (m outputs, each a dot product of column j of A with r) */
    for (long j = 0; j < m; j++) {
        double sum = 0.0;
        for (long i = 0; i < n; i++) {
            sum += A[i * m + j] * r[i];
        }
        s[j] = sum;
    }

    /* q = A * p  (n outputs, each a dot product of row i of A with p) */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        const double *row = A + i * m;
        for (long j = 0; j < m; j++) {
            sum += row[j] * p[j];
        }
        q[i] = sum;
    }
}
