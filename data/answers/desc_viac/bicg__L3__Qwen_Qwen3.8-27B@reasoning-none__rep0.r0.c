#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /*
     * s = A^T * r
     * s has m elements
     * A is n x m row-major: A[i*m + j]
     * r has n elements
     * s[j] = sum over i of A[i][j] * r[i] = sum over i of A[i*m + j] * r[i]
     */
    long i, j;

    for (j = 0; j < m; j++) {
        s[j] = 0.0;
        for (i = 0; i < n; i++) {
            s[j] += A[i * m + j] * r[i];
        }
    }

    /*
     * q = A * p
     * q has n elements
     * p has m elements
     * q[i] = sum over j of A[i][j] * p[j] = sum over j of A[i*m + j] * p[j]
     */
    for (i = 0; i < n; i++) {
        q[i] = 0.0;
        for (j = 0; j < m; j++) {
            q[i] += A[i * m + j] * p[j];
        }
    }
}
