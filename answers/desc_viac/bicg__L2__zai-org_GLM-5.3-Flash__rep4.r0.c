#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    /* q = A p  (row-major traversal over A) */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < m; j++) {
            sum += A[i * m + j] * p[j];
        }
        q[i] = sum;
    }

    /* s = A^T r  (accumulate column-wise into s) */
    for (j = 0; j < m; j++) {
        s[j] = 0.0;
    }
    for (i = 0; i < n; i++) {
        double ri = r[i];
        const double *Arow = A + i * m;
        for (j = 0; j < m; j++) {
            s[j] += Arow[j] * ri;
        }
    }
}
