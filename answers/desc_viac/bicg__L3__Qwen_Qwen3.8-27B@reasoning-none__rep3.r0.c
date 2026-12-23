#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /*
     * s = A^T * r
     * q = A * p
     *
     * A is n x m stored row-major: A[i*m + j]
     * s has m elements (result of A^T * r, where r has n elements)
     * q has n elements (result of A * p, where p has m elements)
     */
    long i, j;

    /* Compute s = A^T * r
     * s[j] = sum_{i=0}^{n-1} A[i][j] * r[i]
     * Since A is row-major, A[i][j] = A[i*m + j]
     */
    for (j = 0; j < m; j++) {
        double sum = 0.0;
        for (i = 0; i < n; i++) {
            sum += A[i * m + j] * r[i];
        }
        s[j] = sum;
    }

    /* Compute q = A * p
     * q[i] = sum_{j=0}^{m-1} A[i][j] * p[j]
     * Since A is row-major, A[i][j] = A[i*m + j]
     */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < m; j++) {
            sum += A[i * m + j] * p[j];
        }
        q[i] = sum;
    }
}
