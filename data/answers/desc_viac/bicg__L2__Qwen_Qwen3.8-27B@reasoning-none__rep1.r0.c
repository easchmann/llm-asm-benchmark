#include <stddef.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    long i, j;

    /* Compute q = A * p, where A is n x m, p is m-vector, q is n-vector.
       q[i] = sum over j of A[i*m + j] * p[j] */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        const double *A_row = A + i * m;
        for (j = 0; j < m; j++) {
            sum += A_row[j] * p[j];
        }
        q[i] = sum;
    }

    /* Compute s = A^T * r, where A is n x m, r is n-vector, s is m-vector.
       s[j] = sum over i of A[i*m + j] * r[i] */
    for (j = 0; j < m; j++) {
        double sum = 0.0;
        for (i = 0; i < n; i++) {
            sum += A[i * m + j] * r[i];
        }
        s[j] = sum;
    }
}
