#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /* Compute s = A^T * r: s has m elements
       s[j] = sum over i from 0 to n-1 of A[i*m + j] * r[i]
    */
    for (long j = 0; j < m; j++) {
        double sum = 0.0;
        for (long i = 0; i < n; i++) {
            sum += A[i * m + j] * r[i];
        }
        s[j] = sum;
    }

    /* Compute q = A * p: q has n elements
       q[i] = sum over j from 0 to m-1 of A[i*m + j] * p[j]
    */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < m; j++) {
            sum += A[i * m + j] * p[j];
        }
        q[i] = sum;
    }
}
